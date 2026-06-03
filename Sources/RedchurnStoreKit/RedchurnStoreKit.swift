import Foundation
import Redchurn

/// Errors surfaced by the StoreKit offer layer. They are thrown from
/// `RedchurnStoreKitOffers.apply(...)` so the cancel-flow controller only
/// records a "saved" outcome when the StoreKit operation actually succeeded.
public enum RedchurnStoreKitError: Error, Equatable {
    case notConfigured
    case productNotFound(String)
    case signingFailed(String)
    case purchaseFailed(String)
    case purchaseCancelled
    case purchasePending
    case offerNotApplicable
    case noActiveScene
}

/// Configuration for the StoreKit offer layer. It needs the SDK key and base URL
/// to request Promotional Offer signatures from the Redchurn backend, and an
/// optional `appAccountToken` to associate purchases with your subscriber.
public struct RedchurnStoreKitConfig: Sendable {
    public var sdkKey: String
    public var apiBaseURL: String
    public var appAccountToken: UUID?

    public init(
        sdkKey: String,
        apiBaseURL: String = RedchurnConstants.defaultAPIBaseURL,
        appAccountToken: UUID? = nil
    ) {
        self.sdkKey = sdkKey
        self.apiBaseURL = Self.normalizeBaseURL(apiBaseURL)
        self.appAccountToken = appAccountToken
    }

    var isValid: Bool { sdkKey.hasPrefix("rdchrn_") }

    static func normalizeBaseURL(_ value: String) -> String {
        var url = value.trimmingCharacters(in: .whitespacesAndNewlines)
        while url.hasSuffix("/") { url.removeLast() }
        return url.isEmpty ? RedchurnConstants.defaultAPIBaseURL : url
    }
}

/// Namespace + shared configuration holder for the StoreKit layer.
public enum RedchurnStoreKit {
    private static let lock = NSLock()
    private static var _config: RedchurnStoreKitConfig?

    /// Configure the StoreKit layer. Usually called for you by
    /// `Redchurn.configureWithStoreKit(...)`.
    public static func configure(_ config: RedchurnStoreKitConfig) {
        lock.lock(); defer { lock.unlock() }
        _config = config
    }

    public static func configure(
        sdkKey: String,
        apiBaseURL: String = RedchurnConstants.defaultAPIBaseURL,
        appAccountToken: UUID? = nil
    ) {
        configure(RedchurnStoreKitConfig(
            sdkKey: sdkKey,
            apiBaseURL: apiBaseURL,
            appAccountToken: appAccountToken
        ))
    }

    static var config: RedchurnStoreKitConfig? {
        lock.lock(); defer { lock.unlock() }
        return _config
    }

    /// SDK version of the StoreKit layer (kept in lockstep with the core SDK).
    public static let version = RedchurnConstants.sdkVersion
}
