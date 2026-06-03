import Foundation
import Redchurn

/// A signed Apple Promotional Offer returned by the Redchurn backend
/// (`POST /api/sdk/v1/pause-signature`). These values feed directly into
/// `Product.PurchaseOption.promotionalOffer(...)`.
public struct RedchurnPromotionalOfferSignature: Sendable, Equatable {
    /// Base64-encoded signature.
    public let signature: String
    /// App Store Connect key identifier.
    public let keyIdentifier: String
    /// Lowercase UUID nonce echoed by the server.
    public let nonce: UUID
    /// Signature timestamp in milliseconds since epoch.
    public let timestamp: Int

    /// Decoded signature bytes for StoreKit (`signature` is base64).
    public var signatureData: Data? { Data(base64Encoded: signature) }
}

/// Requests Promotional Offer signatures from the Redchurn backend using the
/// BYOK App Store Connect key configured in the dashboard. This keeps your
/// private key on the server — the app never sees it.
public struct RedchurnPromotionalOfferSigner: Sendable {
    private let sdkKey: String
    private let apiBaseURL: String
    private let session: URLSession

    public init(sdkKey: String, apiBaseURL: String, session: URLSession = .shared) {
        self.sdkKey = sdkKey
        self.apiBaseURL = apiBaseURL
        self.session = session
    }

    /// Builds the request body sent to `/api/sdk/v1/pause-signature`.
    /// Exposed for testing.
    public static func requestBody(
        productID: String,
        offerID: String,
        applicationUsername: String
    ) -> [String: String] {
        [
            "productId": productID,
            "offerId": offerID,
            "applicationUsername": applicationUsername,
        ]
    }

    public func sign(
        productID: String,
        offerID: String,
        applicationUsername: String
    ) async throws -> RedchurnPromotionalOfferSignature {
        guard let url = URL(string: "\(apiBaseURL)/api/sdk/v1/pause-signature") else {
            throw RedchurnStoreKitError.signingFailed("Invalid base URL")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = RedchurnConstants.requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(
            RedchurnConstants.authorizationPrefix + sdkKey,
            forHTTPHeaderField: "Authorization"
        )
        request.setValue(RedchurnConstants.sdkVersion, forHTTPHeaderField: "X-Redchurn-Sdk-Version")
        request.httpBody = try JSONEncoder().encode(
            Self.requestBody(productID: productID, offerID: offerID, applicationUsername: applicationUsername)
        )

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RedchurnStoreKitError.signingFailed(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw RedchurnStoreKitError.signingFailed("No HTTP response")
        }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(ServerError.self, from: data))?.error
                ?? "HTTP \(http.statusCode)"
            throw RedchurnStoreKitError.signingFailed(message)
        }

        let decoded: SignatureResponse
        do {
            decoded = try JSONDecoder().decode(SignatureResponse.self, from: data)
        } catch {
            throw RedchurnStoreKitError.signingFailed("Malformed signature response")
        }

        guard let nonce = UUID(uuidString: decoded.nonce) else {
            throw RedchurnStoreKitError.signingFailed("Invalid nonce")
        }

        return RedchurnPromotionalOfferSignature(
            signature: decoded.signature,
            keyIdentifier: decoded.keyIdentifier,
            nonce: nonce,
            timestamp: decoded.timestamp
        )
    }

    private struct SignatureResponse: Decodable {
        let signature: String
        let keyIdentifier: String
        let nonce: String
        let timestamp: Int
    }

    private struct ServerError: Decodable {
        let error: String
    }
}
