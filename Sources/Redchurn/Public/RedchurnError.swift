import Foundation

/// Non-fatal error surfaced via ``RedchurnConfig/onError`` and logged when ``RedchurnConfig/debug``
/// is enabled. The SDK never throws these into your app code.
public struct RedchurnError: Error, Equatable, Sendable {
    public enum Code: String, Sendable, Equatable {
        case network
        case timeout
        case unauthorized
        case invalidResponse = "invalid_response"
        case cancelled
        case unknown
    }

    public let code: Code
    public let message: String
    public let underlyingDescription: String?

    public init(code: Code, message: String, underlyingDescription: String? = nil) {
        self.code = code
        self.message = message
        self.underlyingDescription = underlyingDescription
    }

    public static func == (lhs: RedchurnError, rhs: RedchurnError) -> Bool {
        lhs.code == rhs.code && lhs.message == rhs.message
    }
}
