import Foundation
import StoreKit
import Redchurn

#if canImport(UIKit)
import UIKit
#endif

/// Applies Redchurn retention offers natively through StoreKit 2.
///
/// This is what `Redchurn`'s cancel flow delegates to via `onOfferAccepted`.
/// It throws on any failure so the controller only records a "saved" outcome
/// after the store operation actually succeeds.
@available(iOS 15.0, macOS 12.0, *)
public final class RedchurnStoreKitOffers {
    private let config: RedchurnStoreKitConfig
    private let signer: RedchurnPromotionalOfferSigner

    public init(config: RedchurnStoreKitConfig, session: URLSession = .shared) {
        self.config = config
        self.signer = RedchurnPromotionalOfferSigner(
            sdkKey: config.sdkKey,
            apiBaseURL: config.apiBaseURL,
            session: session
        )
    }

    /// Convenience initializer reading the shared `RedchurnStoreKit` config.
    public convenience init?(session: URLSession = .shared) {
        guard let config = RedchurnStoreKit.config else { return nil }
        self.init(config: config, session: session)
    }

    /// Applies the accepted offer. `applicationUsername` should be the same
    /// stable subscriber id you send to Redchurn (typically the App User ID).
    public func apply(
        _ offer: RedchurnResolvedCancelOffer,
        applicationUsername: String
    ) async throws {
        switch RedchurnStoreKitOfferPlanner.plan(for: offer) {
        case .promotionalOffer(let productID, let offerID):
            try await applyPromotionalOffer(
                productID: productID,
                offerID: offerID,
                applicationUsername: applicationUsername
            )

        case .purchaseProduct(let productID):
            try await purchase(productID: productID, promotionalOffer: nil)

        case .manageSubscriptions:
            try await RedchurnStoreKitEntitlements.showManageSubscriptions()

        case .openSupport(let url):
            try await openSupport(url)

        case .unsupported:
            throw RedchurnStoreKitError.offerNotApplicable
        }
    }

    // MARK: - Promotional offer

    private func applyPromotionalOffer(
        productID: String,
        offerID: String,
        applicationUsername: String
    ) async throws {
        let signature = try await signer.sign(
            productID: productID,
            offerID: offerID,
            applicationUsername: applicationUsername
        )
        guard let signatureData = signature.signatureData else {
            throw RedchurnStoreKitError.signingFailed("Signature is not valid base64")
        }

        let option = Product.PurchaseOption.promotionalOffer(
            offerID: offerID,
            keyID: signature.keyIdentifier,
            nonce: signature.nonce,
            signature: signatureData,
            timestamp: signature.timestamp
        )
        try await purchase(productID: productID, promotionalOffer: option)
    }

    // MARK: - Purchase

    private func purchase(
        productID: String,
        promotionalOffer: Product.PurchaseOption?
    ) async throws {
        let products: [Product]
        do {
            products = try await Product.products(for: [productID])
        } catch {
            throw RedchurnStoreKitError.productNotFound(productID)
        }
        guard let product = products.first else {
            throw RedchurnStoreKitError.productNotFound(productID)
        }

        var options: Set<Product.PurchaseOption> = []
        if let promotionalOffer { options.insert(promotionalOffer) }
        if let token = config.appAccountToken { options.insert(.appAccountToken(token)) }

        let result: Product.PurchaseResult
        do {
            result = try await product.purchase(options: options)
        } catch {
            throw RedchurnStoreKitError.purchaseFailed(error.localizedDescription)
        }

        switch result {
        case .success(let verification):
            switch verification {
            case .verified(let transaction):
                await transaction.finish()
            case .unverified:
                throw RedchurnStoreKitError.purchaseFailed("Unverified transaction")
            }
        case .userCancelled:
            throw RedchurnStoreKitError.purchaseCancelled
        case .pending:
            throw RedchurnStoreKitError.purchasePending
        @unknown default:
            throw RedchurnStoreKitError.purchaseFailed("Unknown purchase result")
        }
    }

    // MARK: - Support

    @MainActor
    private func openSupport(_ url: String?) async throws {
        guard let raw = url, let link = URL(string: raw) else {
            throw RedchurnStoreKitError.offerNotApplicable
        }
        #if canImport(UIKit)
        UIApplication.shared.open(link, options: [:], completionHandler: nil)
        #else
        throw RedchurnStoreKitError.offerNotApplicable
        #endif
    }
}
