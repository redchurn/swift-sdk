import Foundation
import Redchurn

@available(iOS 15.0, macOS 12.0, *)
extension Redchurn {

    /// Configure Redchurn for an app that uses **native StoreKit 2** (no
    /// RevenueCat). This boots the core SDK exactly like ``Redchurn/configure``
    /// and also configures the StoreKit offer layer so retention offers can be
    /// applied natively (Promotional Offers, downgrades, manage-subscription).
    ///
    /// `appUserId` is your stable subscriber id (the same value your App Store
    /// Server Notifications → Redchurn webhook is keyed on). When you pass an
    /// `appAccountToken`, it is attached to StoreKit purchases for attribution.
    ///
    /// ```swift
    /// @main
    /// struct MyApp: App {
    ///   init() {
    ///     Redchurn.configureWithStoreKit(
    ///       sdkKey: "rdchrn_live_...",
    ///       appUserId: currentUserId,
    ///       appAccountToken: appAccountToken
    ///     )
    ///   }
    /// }
    /// ```
    @discardableResult
    public static func configureWithStoreKit(
        sdkKey: String,
        appUserId: String? = nil,
        apiBaseURL: String = RedchurnConstants.defaultAPIBaseURL,
        appAccountToken: UUID? = nil,
        notificationsEnabled: Bool = true,
        debug: Bool = false,
        onError: (@Sendable (RedchurnError) -> Void)? = nil
    ) -> Redchurn {
        RedchurnStoreKit.configure(
            sdkKey: sdkKey,
            apiBaseURL: apiBaseURL,
            appAccountToken: appAccountToken
        )
        return Redchurn.configure(
            sdkKey: sdkKey,
            rcAppUserId: appUserId,
            apiBaseURL: apiBaseURL,
            debug: debug,
            notificationsEnabled: notificationsEnabled,
            onError: onError
        )
    }

    /// Builds an `onOfferAccepted` handler that applies the accepted offer via
    /// StoreKit 2. Plug it straight into `RedchurnCancelFlowController`.
    ///
    /// ```swift
    /// RedchurnCancelFlowController(
    ///   rcAppUserId: currentUserId,
    ///   onOfferAccepted: Redchurn.storeKitOfferHandler(applicationUsername: currentUserId)
    /// )
    /// ```
    ///
    /// The handler throws on failure, so a "saved" outcome is only recorded
    /// after the StoreKit operation actually succeeds.
    public static func storeKitOfferHandler(
        applicationUsername: String
    ) -> (RedchurnResolvedCancelOffer) async throws -> Void {
        return { offer in
            guard let offers = RedchurnStoreKitOffers() else {
                throw RedchurnStoreKitError.notConfigured
            }
            try await offers.apply(offer, applicationUsername: applicationUsername)
        }
    }
}
