import Foundation
import Redchurn

/// The concrete StoreKit 2 action that should be taken to honour a Redchurn
/// retention offer accepted by the subscriber.
///
/// This mapping is **pure** (no StoreKit calls) so it can be unit tested and
/// reasoned about independently from the live StoreKit environment.
public enum RedchurnStoreKitOfferPlan: Equatable, Sendable {
    /// Apply an Apple Promotional Offer to an active subscription
    /// (used for `discount`, and `pause` when configured as a promo offer).
    case promotionalOffer(productID: String, offerID: String)

    /// Purchase a different product (used for `downgrade`, and `win_back`).
    case purchaseProduct(productID: String)

    /// Send the subscriber to the system manage-subscriptions sheet
    /// (used for `pause` with the manage-subscription strategy, or as a
    /// fallback when no product/offer identifiers are configured).
    case manageSubscriptions

    /// Open a support URL (used for the `support` offer).
    case openSupport(url: String?)

    /// The offer cannot be applied natively via StoreKit with the current config.
    case unsupported
}

public enum RedchurnStoreKitOfferPlanner {
    /// Resolves the StoreKit action for a resolved cancel offer using the
    /// dashboard config. `pauseMonths` (when present) selects the matching iOS
    /// promo offer for a pause.
    public static func plan(for offer: RedchurnResolvedCancelOffer) -> RedchurnStoreKitOfferPlan {
        let config = offer.config

        switch offer.offerKey {
        case .discount:
            if let productID = config.string("ios_product_id"),
               let offerID = config.string("ios_offer_id"),
               !productID.isEmpty, !offerID.isEmpty {
                return .promotionalOffer(productID: productID, offerID: offerID)
            }
            return .unsupported

        case .pause:
            let strategy = config.string("ios_strategy") ?? "manage_subscription"
            if strategy == "promo_offer",
               let match = matchingPauseOffer(config: config, months: offer.pauseMonths) {
                return .promotionalOffer(productID: match.productID, offerID: match.offerID)
            }
            return .manageSubscriptions

        case .downgrade:
            if let productID = downgradeProductID(config: config), !productID.isEmpty {
                return .purchaseProduct(productID: productID)
            }
            return .manageSubscriptions

        case .support:
            return .openSupport(url: config.string("contact_url"))
        }
    }

    // MARK: - Helpers

    private struct PauseOfferMatch {
        let productID: String
        let offerID: String
    }

    private static func matchingPauseOffer(
        config: [String: RedchurnJSONValue],
        months: Int?
    ) -> PauseOfferMatch? {
        guard let raw = config.array("ios_offers") else { return nil }
        let offers: [PauseOfferMatch] = raw.compactMap { entry in
            guard let obj = entry.objectValue,
                  let productID = obj.string("product_id"),
                  let offerID = obj.string("offer_id"),
                  !productID.isEmpty, !offerID.isEmpty else { return nil }
            return PauseOfferMatch(productID: productID, offerID: offerID)
        }
        guard !offers.isEmpty else { return nil }

        if let months {
            // Prefer an offer whose `months` matches the chosen pause duration.
            for (index, entry) in raw.enumerated() {
                if entry.objectValue?.int("months") == months, index < offers.count {
                    return offers[index]
                }
            }
        }
        return offers.first
    }

    private static func downgradeProductID(config: [String: RedchurnJSONValue]) -> String? {
        guard let paths = config.array("paths") else { return nil }
        for path in paths {
            guard let obj = path.objectValue else { continue }
            if let id = obj.string("ios_product_id"), !id.isEmpty { return id }
            if let id = obj.string("target_product_id"), !id.isEmpty { return id }
        }
        return nil
    }
}
