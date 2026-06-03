import XCTest
@testable import Redchurn

final class RedchurnConfigTests: XCTestCase {
    func testNormalizesBaseURL() {
        let config = RedchurnConfig(
            sdkKey: "rdchrn_live_abc",
            apiBaseURL: "https://app.redchurn.io//"
        )
        XCTAssertEqual(config.apiBaseURL, "https://app.redchurn.io")
    }

    func testInvalidKeyMarkedAsSuch() {
        let config = RedchurnConfig(sdkKey: "")
        XCTAssertFalse(config.isValid)
    }

    func testValidKeyMarkedAsSuch() {
        let config = RedchurnConfig(sdkKey: "rdchrn_live_abc")
        XCTAssertTrue(config.isValid)
    }

    func testCacheTTLClampedToZero() {
        let config = RedchurnConfig(sdkKey: "rdchrn_live_x", configCacheTTL: -10)
        XCTAssertEqual(config.configCacheTTL, 0)
    }
}

final class RedchurnRemoteConfigTests: XCTestCase {
    func testDecodesFullConfig() throws {
        let json = """
        {
          "version": 12,
          "updatedAt": "2026-05-27T07:00:00Z",
          "locale": "en",
          "enabledLocales": ["en", "fr"],
          "app": { "id": "app_1", "name": "Demo" },
          "branding": { "ctaUrl": "https://demo.app", "ctaLabel": "Open" },
          "workflows": [
            { "flow": "cancel_save", "enabled": true, "inAppEnabled": true, "emailEnabled": false },
            { "flow": "billing_recovery", "enabled": true, "inAppEnabled": false, "emailEnabled": true },
            { "flow": "win_back", "enabled": false, "inAppEnabled": false, "emailEnabled": false }
          ],
          "cancelOffers": [
            { "offerKey": "pause", "label": "Pause", "helper": "Take a break", "config": {} },
            { "offerKey": "discount", "label": "20% off", "helper": "", "config": { "percent": 20 } }
          ],
          "cancelSurvey": {
            "title": "Why leave?",
            "message": "Help us improve",
            "reasons": [
              {
                "reasonKey": "too_expensive",
                "label": "Too expensive",
                "offerKeys": ["discount"],
                "offersTitle": "Special offer",
                "offersMessage": "Try this discount"
              }
            ]
          },
          "copies": {
            "cancelSave":      { "title": "Wait", "message": "Try this", "declineLabel": "Cancel anyway" },
            "billingRecovery": { "title": "Update card", "message": "Payment failed", "ctaLabel": "Fix" },
            "winBack":         { "title": "Come back", "message": "We miss you", "ctaLabel": "Reactivate", "dismissLabel": "Later" }
          }
        }
        """.data(using: .utf8)!
        let config = try JSONDecoder().decode(RedchurnRemoteConfig.self, from: json)

        XCTAssertEqual(config.version, 12)
        XCTAssertEqual(config.cancelOffers.count, 2)
        XCTAssertEqual(config.cancelSurvey?.reasons.count, 1)
        XCTAssertTrue(config.isFlowInAppEnabled(.cancelSave))
        XCTAssertFalse(config.isFlowInAppEnabled(.billingRecovery))
        XCTAssertFalse(config.isFlowInAppEnabled(.winBack))
        XCTAssertEqual(config.copies.cancelSave.declineLabel, "Cancel anyway")
        XCTAssertEqual(config.copies.winBack.dismissLabel, "Later")
    }
}

final class RedchurnErrorTests: XCTestCase {
    func testEqualityIgnoresUnderlyingDescription() {
        let a = RedchurnError(code: .network, message: "x", underlyingDescription: "a")
        let b = RedchurnError(code: .network, message: "x", underlyingDescription: "b")
        XCTAssertEqual(a, b)
    }
}

final class RedchurnJSONValueTests: XCTestCase {
    func testRoundTripsScalars() throws {
        let encoder = JSONEncoder()
        let decoder = JSONDecoder()

        let cases: [RedchurnJSONValue] = [
            .string("hi"), .int(42), .double(3.14), .bool(true), .null
        ]

        for value in cases {
            let data = try encoder.encode(value)
            let decoded = try decoder.decode(RedchurnJSONValue.self, from: data)
            XCTAssertEqual(jsonString(of: value), jsonString(of: decoded))
        }
    }

    private func jsonString(of value: RedchurnJSONValue) -> String {
        let data = (try? JSONEncoder().encode(value)) ?? Data()
        return String(data: data, encoding: .utf8) ?? ""
    }
}

final class RedchurnNotificationRoutingTests: XCTestCase {
    func testParsesBillingRecoveryPayload() {
        let flow = RedchurnNotificationRouting.flow(from: [
            "redchurn": true,
            "flow": RedchurnFlow.billingRecovery.rawValue,
            "stepKey": "n1"
        ])
        XCTAssertEqual(flow, .billingRecovery)
    }

    func testIgnoresUnrelatedPayload() {
        XCTAssertNil(RedchurnNotificationRouting.flow(from: ["flow": "other"]))
        XCTAssertNil(RedchurnNotificationRouting.flow(from: [:]))
    }

    func testHandlePostsNotification() {
        let exp = expectation(forNotification: .redchurnDidOpenFromNotification, object: nil) { note in
            (note.object as? RedchurnFlow) == .winBack
        }
        _ = RedchurnNotificationRouting.handleNotificationResponse(userInfo: [
            "redchurn": true,
            "flow": RedchurnFlow.winBack.rawValue
        ])
        wait(for: [exp], timeout: 1)
    }
}

final class RedchurnNotificationScheduleTests: XCTestCase {
    func testImmediateDelayUsesLeadTime() {
        let anchor = Date(timeIntervalSince1970: 1_000_000)
        let now = Date(timeIntervalSince1970: 1_000_100)
        let fire = RedchurnNotificationSchedule.computeFireDate(
            anchor: anchor,
            delayHours: 0,
            sendTimeUtc: "09:00",
            now: now
        )
        XCTAssertEqual(fire.timeIntervalSince1970, now.addingTimeInterval(5).timeIntervalSince1970, accuracy: 0.001)
    }

    func testDelayedStepSnapsToUtcClock() {
        let anchor = Date(timeIntervalSince1970: 0)
        let fire = RedchurnNotificationSchedule.computeFireDate(
            anchor: anchor,
            delayHours: 72,
            sendTimeUtc: "09:00",
            now: Date(timeIntervalSince1970: -1)
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: fire)
        XCTAssertEqual(components.hour, 9)
        XCTAssertEqual(components.minute, 0)
    }
}
