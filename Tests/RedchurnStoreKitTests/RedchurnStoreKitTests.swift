import XCTest
@testable import RedchurnStoreKit
import Redchurn

final class RedchurnStoreKitTests: XCTestCase {

    private func offer(
        _ key: RedchurnCancelOfferKey,
        config: [String: RedchurnJSONValue],
        pauseMonths: Int? = nil
    ) -> RedchurnResolvedCancelOffer {
        RedchurnResolvedCancelOffer(
            offerKey: key,
            label: "Label",
            helper: "Helper",
            config: config,
            pauseMonths: pauseMonths
        )
    }

    // MARK: - Offer plan

    func testDiscountWithIosIdsBecomesPromotionalOffer() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.discount, config: [
            "percent": .int(50),
            "ios_product_id": .string("pro_monthly"),
            "ios_offer_id": .string("save50"),
        ]))
        XCTAssertEqual(plan, .promotionalOffer(productID: "pro_monthly", offerID: "save50"))
    }

    func testDiscountWithoutIosIdsIsUnsupported() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.discount, config: [
            "percent": .int(50),
            "coupon_code": .string("SAVE50"),
        ]))
        XCTAssertEqual(plan, .unsupported)
    }

    func testPausePromoOfferPicksMatchingMonths() {
        let config: [String: RedchurnJSONValue] = [
            "ios_strategy": .string("promo_offer"),
            "ios_offers": .array([
                .object(["months": .int(1), "product_id": .string("pro"), "offer_id": .string("pause1")]),
                .object(["months": .int(3), "product_id": .string("pro"), "offer_id": .string("pause3")]),
            ]),
        ]
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.pause, config: config, pauseMonths: 3))
        XCTAssertEqual(plan, .promotionalOffer(productID: "pro", offerID: "pause3"))
    }

    func testPauseManageStrategyGoesToManageSubscriptions() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.pause, config: [
            "ios_strategy": .string("manage_subscription"),
            "months": .array([.int(1), .int(3)]),
        ]))
        XCTAssertEqual(plan, .manageSubscriptions)
    }

    func testDowngradePicksIosProductId() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.downgrade, config: [
            "paths": .array([
                .object(["ios_product_id": .string("basic_monthly")]),
            ]),
        ]))
        XCTAssertEqual(plan, .purchaseProduct(productID: "basic_monthly"))
    }

    func testDowngradeWithoutProductFallsBackToManage() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.downgrade, config: [
            "paths": .array([.object(["from_plan_label": .string("Pro")])]),
        ]))
        XCTAssertEqual(plan, .manageSubscriptions)
    }

    func testSupportOpensContactUrl() {
        let plan = RedchurnStoreKitOfferPlanner.plan(for: offer(.support, config: [
            "contact_url": .string("https://help.example.com"),
        ]))
        XCTAssertEqual(plan, .openSupport(url: "https://help.example.com"))
    }

    // MARK: - Signer body

    func testSignerRequestBody() {
        let body = RedchurnPromotionalOfferSigner.requestBody(
            productID: "pro_monthly",
            offerID: "save50",
            applicationUsername: "user_123"
        )
        XCTAssertEqual(body["productId"], "pro_monthly")
        XCTAssertEqual(body["offerId"], "save50")
        XCTAssertEqual(body["applicationUsername"], "user_123")
    }

    // MARK: - Config

    func testConfigValidity() {
        XCTAssertTrue(RedchurnStoreKitConfig(sdkKey: "rdchrn_live_abc").isValid)
        XCTAssertFalse(RedchurnStoreKitConfig(sdkKey: "nope").isValid)
    }

    func testConfigNormalizesBaseURL() {
        let config = RedchurnStoreKitConfig(sdkKey: "rdchrn_live_abc", apiBaseURL: "https://staging.redchurn.io/")
        XCTAssertEqual(config.apiBaseURL, "https://staging.redchurn.io")
    }

    // MARK: - JSON accessors

    func testJSONValueAccessors() {
        XCTAssertEqual(RedchurnJSONValue.string("hi").stringValue, "hi")
        XCTAssertEqual(RedchurnJSONValue.int(5).intValue, 5)
        XCTAssertEqual(RedchurnJSONValue.double(2.0).intValue, 2)
        XCTAssertEqual(RedchurnJSONValue.bool(true).boolValue, true)
    }
}
