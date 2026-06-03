import Foundation

public enum RedchurnConstants {
    /// SDK semantic version. Sent in headers and on /register.
    public static let sdkVersion = "0.4.0"

    /// Default API host. Override via ``RedchurnConfig/apiBaseURL`` only for dev / staging.
    public static let defaultAPIBaseURL = "https://app.redchurn.io"

    /// Local remote-config cache TTL (seconds).
    public static let configCacheTTL: TimeInterval = 60

    /// Poll interval for the lightweight `/version` endpoint (seconds).
    public static let versionPollInterval: TimeInterval = 60

    /// Hard request timeout (seconds). Requests are aborted past this point.
    public static let requestTimeout: TimeInterval = 12

    /// Maximum retry attempts for retryable verbs (outcomes mostly).
    public static let maxRetryAttempts = 2

    /// Base back-off between retries (seconds). Multiplied by attempt number.
    public static let retryBaseDelay: TimeInterval = 0.5

    /// Minimum interval between two foreground heartbeats (seconds).
    public static let appStateForegroundDebounce: TimeInterval = 30

    /// Authorization header prefix the API expects.
    public static let authorizationPrefix = "Bearer "
}
