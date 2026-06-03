import Foundation

/// Thread-safe HTTP client that talks to the Redchurn REST API.
///
/// Implements:
/// * 12 s hard timeout (per attempt)
/// * Up to 2 retries with exponential back-off for retryable verbs
/// * Authorization header injection
/// * Bounded local cache for the remote config
actor RedchurnAPIClient {
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder
    private let logger: RedchurnLogger
    private var config: RedchurnConfig

    private struct ConfigCacheEntry {
        let expiresAt: Date
        let value: RedchurnRemoteConfig
    }

    private var configCache: ConfigCacheEntry?

    init(
        config: RedchurnConfig,
        logger: RedchurnLogger,
        session: URLSession = .shared
    ) {
        self.config = config
        self.logger = logger
        self.session = session
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    func updateConfig(_ next: RedchurnConfig) {
        self.config = next
        self.configCache = nil
    }

    func cachedConfigVersion() -> Int? {
        configCache?.value.version
    }

    func invalidateConfigCache() {
        configCache = nil
    }

    // MARK: Endpoints

    @discardableResult
    func register(rcAppUserId: String?) async -> Result<Void, RedchurnError> {
        struct Body: Encodable {
            let platform: String
            let sdkVersion: String
            let rcAppUserId: String?
            let locale: String?
        }
        let body = Body(
            platform: config.platform.rawValue,
            sdkVersion: RedchurnConstants.sdkVersion,
            rcAppUserId: rcAppUserId ?? config.rcAppUserId,
            locale: config.locale
        )
        let result: Result<EmptyResponse, RedchurnError> =
            await request(method: .post, path: "/api/sdk/v1/register", body: body)
        return result.map { _ in () }
    }

    /// Register an APNs device token for server push so Redchurn can reach the
    /// subscriber even when the app is closed.
    @discardableResult
    func registerPushToken(
        _ token: String,
        provider: String = "apns"
    ) async -> Result<Void, RedchurnError> {
        struct Body: Encodable {
            let platform: String
            let sdkVersion: String
            let rcAppUserId: String?
            let locale: String?
            let pushToken: String
            let pushProvider: String
            let pushEnvironment: String
        }
        #if DEBUG
        let pushEnvironment = "sandbox"
        #else
        let pushEnvironment = "production"
        #endif
        let body = Body(
            platform: config.platform.rawValue,
            sdkVersion: RedchurnConstants.sdkVersion,
            rcAppUserId: config.rcAppUserId,
            locale: config.locale,
            pushToken: token,
            pushProvider: provider,
            pushEnvironment: pushEnvironment
        )
        let result: Result<EmptyResponse, RedchurnError> =
            await request(method: .post, path: "/api/sdk/v1/register", body: body)
        return result.map { _ in () }
    }

    func fetchConfig(force: Bool = false) async -> Result<RedchurnRemoteConfig, RedchurnError> {
        if !force, let cached = configCache, cached.expiresAt > Date() {
            return .success(cached.value)
        }

        struct Envelope: Decodable { let config: RedchurnRemoteConfig }
        let result: Result<Envelope, RedchurnError> =
            await request(method: .get, path: localePath("/api/sdk/v1/config"))

        switch result {
        case .success(let envelope):
            configCache = ConfigCacheEntry(
                expiresAt: Date().addingTimeInterval(config.configCacheTTL),
                value: envelope.config
            )
            return .success(envelope.config)
        case .failure(let error):
            return .failure(error)
        }
    }

    struct VersionResponse: Decodable, Sendable {
        let version: Int
        let updatedAt: String
    }

    func fetchVersion() async -> Result<VersionResponse, RedchurnError> {
        await request(method: .get, path: "/api/sdk/v1/version")
    }

    func fetchPrompts(rcAppUserId: String) async -> Result<[RedchurnPrompt], RedchurnError> {
        guard let encoded = rcAppUserId.addingPercentEncoding(
            withAllowedCharacters: .urlQueryAllowed
        ) else {
            return .failure(.init(code: .invalidResponse, message: "Invalid rcAppUserId"))
        }
        struct Envelope: Decodable { let prompts: [RedchurnPrompt]? }
        let result: Result<Envelope, RedchurnError> = await request(
            method: .get,
            path: localePath("/api/sdk/v1/prompts?rcAppUserId=\(encoded)")
        )
        return result.map { $0.prompts ?? [] }
    }

    func trackEvent(_ payload: RedchurnEventPayload) async -> Result<Void, RedchurnError> {
        let result: Result<EmptyResponse, RedchurnError> = await request(
            method: .post, path: "/api/sdk/v1/events", body: payload
        )
        return result.map { _ in () }
    }

    func recordOutcome(_ payload: RedchurnOutcomePayload) async -> Result<Void, RedchurnError> {
        let result: Result<EmptyResponse, RedchurnError> = await request(
            method: .post,
            path: "/api/sdk/v1/outcomes",
            body: payload,
            retryable: true
        )
        return result.map { _ in () }
    }

    // MARK: Core request

    private struct EmptyResponse: Decodable, Sendable {}

    private enum HTTPMethod: String {
        case get = "GET"
        case post = "POST"
    }

    private func request<R: Decodable>(
        method: HTTPMethod,
        path: String,
        body: (any Encodable)? = nil,
        retryable: Bool = false
    ) async -> Result<R, RedchurnError> {
        let maxAttempts = retryable ? RedchurnConstants.maxRetryAttempts + 1 : 1
        var lastError: RedchurnError = .init(code: .unknown, message: "Request failed.")

        for attempt in 0..<maxAttempts {
            if attempt > 0 {
                let delay = RedchurnConstants.retryBaseDelay * Double(attempt)
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                logger.log("Retrying \(method.rawValue) \(path) (attempt \(attempt + 1))")
            }

            switch await singleAttempt(method: method, path: path, body: body) as Result<R, RedchurnError> {
            case .success(let value):
                return .success(value)
            case .failure(let error):
                lastError = error
                if error.code == .unauthorized || error.code == .invalidResponse {
                    return .failure(error)
                }
            }
        }

        return .failure(lastError)
    }

    private func singleAttempt<R: Decodable>(
        method: HTTPMethod,
        path: String,
        body: (any Encodable)?
    ) async -> Result<R, RedchurnError> {
        guard let url = URL(string: "\(config.apiBaseURL)\(path)") else {
            return .failure(.init(code: .invalidResponse, message: "Invalid URL: \(path)"))
        }

        var request = URLRequest(url: url, timeoutInterval: RedchurnConstants.requestTimeout)
        request.httpMethod = method.rawValue
        request.setValue(
            RedchurnConstants.authorizationPrefix + config.sdkKey,
            forHTTPHeaderField: "Authorization"
        )
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(RedchurnConstants.sdkVersion, forHTTPHeaderField: "X-Redchurn-Sdk-Version")
        if let locale = config.locale, !locale.isEmpty {
            request.setValue(locale, forHTTPHeaderField: "Accept-Language")
        }

        if let body {
            do {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = try encoder.encode(AnyEncodable(body))
            } catch {
                return .failure(.init(
                    code: .invalidResponse,
                    message: "Could not encode body",
                    underlyingDescription: String(describing: error)
                ))
            }
        }

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .failure(.init(code: .invalidResponse, message: "No HTTP response"))
            }

            if http.statusCode == 401 {
                let error = RedchurnError(code: .unauthorized, message: "Invalid SDK key.")
                logger.report(error)
                return .failure(error)
            }

            if http.statusCode == 429 {
                let error = RedchurnError(code: .network, message: "Rate limited. Retry later.")
                logger.report(error)
                return .failure(error)
            }

            if !(200..<300).contains(http.statusCode) {
                let message = extractErrorMessage(from: data) ?? "Request failed (\(http.statusCode))."
                let error = RedchurnError(code: .invalidResponse, message: message)
                logger.report(error)
                return .failure(error)
            }

            if data.isEmpty {
                if let empty = EmptyResponse() as Any as? R {
                    return .success(empty)
                }
                let error = RedchurnError(code: .invalidResponse, message: "Empty response body.")
                logger.report(error)
                return .failure(error)
            }

            do {
                let decoded = try decoder.decode(R.self, from: data)
                return .success(decoded)
            } catch {
                if let empty = EmptyResponse() as Any as? R {
                    return .success(empty)
                }
                let err = RedchurnError(
                    code: .invalidResponse,
                    message: "Could not decode response.",
                    underlyingDescription: String(describing: error)
                )
                logger.report(err)
                return .failure(err)
            }
        } catch let urlError as URLError {
            let code: RedchurnError.Code =
                urlError.code == .timedOut ? .timeout :
                urlError.code == .cancelled ? .cancelled : .network
            let error = RedchurnError(
                code: code,
                message: urlError.localizedDescription,
                underlyingDescription: String(describing: urlError)
            )
            logger.report(error)
            return .failure(error)
        } catch {
            let err = RedchurnError(
                code: .network,
                message: "Network request failed.",
                underlyingDescription: String(describing: error)
            )
            logger.report(err)
            return .failure(err)
        }
    }

    private func extractErrorMessage(from data: Data) -> String? {
        guard !data.isEmpty,
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = json["error"] as? String else { return nil }
        return error
    }

    private func localePath(_ path: String) -> String {
        guard let locale = config.locale?.trimmingCharacters(in: .whitespacesAndNewlines),
              !locale.isEmpty else { return path }
        guard let encoded = locale.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return path
        }
        let separator = path.contains("?") ? "&" : "?"
        return "\(path)\(separator)locale=\(encoded)"
    }
}

/// Type erasure for any `Encodable` value.
private struct AnyEncodable: Encodable {
    private let _encode: (Encoder) throws -> Void
    init(_ value: any Encodable) {
        self._encode = { encoder in
            try value.encode(to: encoder)
        }
    }
    func encode(to encoder: Encoder) throws {
        try _encode(encoder)
    }
}
