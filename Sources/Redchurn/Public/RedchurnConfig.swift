import Foundation

/// Platform identifier sent on register.
public enum RedchurnPlatform: String, Sendable {
    case ios
    case android
}

/// SDK configuration passed to ``Redchurn/configure(_:)``.
///
/// The only required field is ``sdkKey``. All other knobs have safe defaults.
public struct RedchurnConfig: Sendable {
    /// Live SDK key from your Redchurn dashboard (`rdchrn_live_...`).
    public var sdkKey: String

    /// API base URL. Defaults to `https://app.redchurn.io`. Override for dev / staging.
    public var apiBaseURL: String

    /// RevenueCat App User ID. Required to fetch prompts and record outcomes.
    /// Can be set later via ``Redchurn/setRCAppUserId(_:)``.
    public var rcAppUserId: String?

    /// Platform — auto-resolved to `.ios` on iOS builds.
    public var platform: RedchurnPlatform

    /**
     * Device locale (e.g. "fr-FR"). When omitted the SDK detects the preferred
     * language automatically. The server normalises it and falls back to EN.
     */
    public var locale: String?

    /// Print SDK diagnostics via `print()` when enabled. Keep `false` in production builds.
    public var debug: Bool

    /// Disable automatic register + heartbeat at boot.
    public var autoRegister: Bool

    /// Disable automatic remote-config prefetch at boot.
    public var prefetchConfig: Bool

    /// `/version` poll interval (seconds). Set to `0` to disable.
    public var versionPollInterval: TimeInterval

    /// Local config cache TTL (seconds).
    public var configCacheTTL: TimeInterval

    /// Non-fatal error callback. Wrapped in `try/catch` so it can never crash the SDK.
    public var onError: (@Sendable (RedchurnError) -> Void)?

    /// Enable local notification scheduling for billing / win-back. Default: true.
    public var notificationsEnabled: Bool

    public init(
        sdkKey: String,
        apiBaseURL: String = RedchurnConstants.defaultAPIBaseURL,
        rcAppUserId: String? = nil,
        platform: RedchurnPlatform = .ios,
        locale: String? = RedchurnConfig.detectDeviceLocale(),
        debug: Bool = false,
        autoRegister: Bool = true,
        prefetchConfig: Bool = true,
        versionPollInterval: TimeInterval = RedchurnConstants.versionPollInterval,
        configCacheTTL: TimeInterval = RedchurnConstants.configCacheTTL,
        notificationsEnabled: Bool = true,
        onError: (@Sendable (RedchurnError) -> Void)? = nil
    ) {
        self.sdkKey = sdkKey
        self.apiBaseURL = Self.normalizeBaseURL(apiBaseURL)
        self.rcAppUserId = rcAppUserId
        self.platform = platform
        self.locale = locale
        self.debug = debug
        self.autoRegister = autoRegister
        self.prefetchConfig = prefetchConfig
        self.versionPollInterval = versionPollInterval
        self.configCacheTTL = max(0, configCacheTTL)
        self.notificationsEnabled = notificationsEnabled
        self.onError = onError
    }

    /// Whether the configuration looks valid enough to make network calls.
    /// We don't hard-fail on missing key — just degrade to no-op.
    public var isValid: Bool {
        sdkKey.hasPrefix("rdchrn_")
    }

    static func normalizeBaseURL(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        return trimmed
    }

    static func detectDeviceLocale() -> String? {
        Locale.preferredLanguages.first
    }
}
