import Foundation
import StoreKit

#if canImport(UIKit)
import UIKit
#endif

/// Helpers around StoreKit 2 entitlements and the system manage-subscriptions
/// sheet. For apps not using RevenueCat, these let you read the local
/// subscription state and route the subscriber to Apple's pause/cancel UI.
@available(iOS 15.0, macOS 12.0, *)
public enum RedchurnStoreKitEntitlements {

    /// Returns `true` when the user has at least one active auto-renewable
    /// subscription according to the current StoreKit entitlements.
    public static func isSubscribed() async -> Bool {
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productType == .autoRenewable, transaction.revocationDate == nil {
                if let expiration = transaction.expirationDate, expiration < Date() { continue }
                return true
            }
        }
        return false
    }

    /// Product identifiers of currently active subscriptions.
    public static func activeSubscriptionProductIDs() async -> [String] {
        var ids: [String] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productType == .autoRenewable, transaction.revocationDate == nil {
                ids.append(transaction.productID)
            }
        }
        return ids
    }

    /// Presents the system manage-subscriptions sheet (iOS 15+). Used for the
    /// pause "manage subscription" strategy and as a safe fallback.
    @MainActor
    public static func showManageSubscriptions() async throws {
        #if os(iOS)
        guard let scene = activeWindowScene() else {
            throw RedchurnStoreKitError.noActiveScene
        }
        do {
            try await AppStore.showManageSubscriptions(in: scene)
        } catch {
            throw RedchurnStoreKitError.purchaseFailed(error.localizedDescription)
        }
        #else
        throw RedchurnStoreKitError.noActiveScene
        #endif
    }

    #if os(iOS)
    @MainActor
    static func activeWindowScene() -> UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
            ?? UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    }
    #endif
}
