import Foundation

// MARK: - Flow

public enum RedchurnFlow: String, Codable, Sendable, CaseIterable {
    case billingRecovery = "billing_recovery"
    case cancelSave = "cancel_save"
    case winBack = "win_back"
}

// MARK: - Cancel offers

public enum RedchurnCancelOfferKey: String, Codable, Sendable {
    case pause
    case downgrade
    case discount
    case support
}

public enum RedchurnCancelFlowStep: String, Codable, Sendable {
    case survey
    case offers
}

public struct RedchurnCancelSurveyReason: Codable, Sendable, Identifiable {
    public let reasonKey: String
    public let label: String
    public let offerKeys: [RedchurnCancelOfferKey]
    public let offersTitle: String
    public let offersMessage: String

    public var id: String { reasonKey }
}

public struct RedchurnCancelSurvey: Codable, Sendable {
    public let title: String
    public let message: String
    public let reasons: [RedchurnCancelSurveyReason]
}

public struct RedchurnCancelOffer: Codable, Sendable, Identifiable {
    public let offerKey: RedchurnCancelOfferKey
    public let label: String
    public let helper: String
    public let config: [String: RedchurnJSONValue]

    public var id: String { offerKey.rawValue }

    public init(
        offerKey: RedchurnCancelOfferKey,
        label: String,
        helper: String,
        config: [String: RedchurnJSONValue] = [:]
    ) {
        self.offerKey = offerKey
        self.label = label
        self.helper = helper
        self.config = config
    }
}

// MARK: - In-app copy

public struct RedchurnCancelSaveCopy: Codable, Sendable {
    public let title: String
    public let message: String
    public let declineLabel: String
    public let surveyTitle: String?
    public let surveyMessage: String?
    public let style: [String: RedchurnJSONValue]?
    public let offerUi: RedchurnCancelOfferUiStrings?

    public init(
        title: String,
        message: String,
        declineLabel: String,
        surveyTitle: String? = nil,
        surveyMessage: String? = nil,
        style: [String: RedchurnJSONValue]? = nil,
        offerUi: RedchurnCancelOfferUiStrings? = nil
    ) {
        self.title = title
        self.message = message
        self.declineLabel = declineLabel
        self.surveyTitle = surveyTitle
        self.surveyMessage = surveyMessage
        self.style = style
        self.offerUi = offerUi
    }
}

public struct RedchurnCancelOfferUiStrings: Codable, Sendable {
    public let choosePauseDuration: String
    public let selectDuration: String
    public let pauseForOne: String
    public let pauseForMany: String
    public let discountSummaryOne: String
    public let discountSummaryMany: String
    public let pauseMonthShort: String

    public static let `default` = RedchurnCancelOfferUiStrings(
        choosePauseDuration: "Choose pause duration",
        selectDuration: "Select a duration",
        pauseForOne: "Pause for 1 month",
        pauseForMany: "Pause for {months} months",
        discountSummaryOne: "1 month at {percent}% off",
        discountSummaryMany: "{months} months at {percent}% off",
        pauseMonthShort: "{months} mo"
    )
}

public struct RedchurnPushNotificationCopy: Codable, Sendable, Identifiable {
    public let stepKey: String
    public let delayHours: Int
    public let sendTimeUtc: String?
    public let isActive: Bool?
    public let title: String
    public let message: String

    public var id: String { stepKey }

    public var isEnabled: Bool { isActive ?? true }
}

public struct RedchurnBillingRecoveryCopy: Codable, Sendable {
    public let title: String
    public let message: String
    public let ctaLabel: String
    public let dismissLabel: String?
    public let style: [String: RedchurnJSONValue]?
    public let notifications: [RedchurnPushNotificationCopy]?

    public init(
        title: String,
        message: String,
        ctaLabel: String,
        dismissLabel: String? = nil,
        style: [String: RedchurnJSONValue]? = nil,
        notifications: [RedchurnPushNotificationCopy]? = nil
    ) {
        self.title = title
        self.message = message
        self.ctaLabel = ctaLabel
        self.dismissLabel = dismissLabel
        self.style = style
        self.notifications = notifications
    }
}

public struct RedchurnWinBackCopy: Codable, Sendable {
    public let title: String
    public let message: String
    public let ctaLabel: String
    public let dismissLabel: String?
    public let style: [String: RedchurnJSONValue]?
    public let notifications: [RedchurnPushNotificationCopy]?

    public init(
        title: String,
        message: String,
        ctaLabel: String,
        dismissLabel: String? = nil,
        style: [String: RedchurnJSONValue]? = nil,
        notifications: [RedchurnPushNotificationCopy]? = nil
    ) {
        self.title = title
        self.message = message
        self.ctaLabel = ctaLabel
        self.dismissLabel = dismissLabel
        self.style = style
        self.notifications = notifications
    }
}

public struct RedchurnInAppCopies: Codable, Sendable {
    public let cancelSave: RedchurnCancelSaveCopy
    public let billingRecovery: RedchurnBillingRecoveryCopy
    public let winBack: RedchurnWinBackCopy
}

// MARK: - Remote config

public struct RedchurnAppSummary: Codable, Sendable {
    public let id: String
    public let name: String
}

public struct RedchurnBranding: Codable, Sendable {
    public let ctaUrl: String?
    public let ctaLabel: String
}

public struct RedchurnWorkflow: Codable, Sendable {
    public let flow: RedchurnFlow
    public let enabled: Bool
    public let inAppEnabled: Bool
    public let emailEnabled: Bool
}

public struct RedchurnCampaignSummary: Codable, Sendable {
    public let flow: RedchurnFlow
    public let campaignId: String?
    public let campaignName: String?
    public let enabledInAppLocales: [String]?
}

public struct RedchurnRemoteConfig: Codable, Sendable {
    public let version: Int
    public let updatedAt: String
    public let locale: String?
    public let enabledLocales: [String]?
    public let copyValidationError: String?
    public let app: RedchurnAppSummary
    public let branding: RedchurnBranding
    public let workflows: [RedchurnWorkflow]
    public let campaigns: [RedchurnCampaignSummary]?
    public let cancelOffers: [RedchurnCancelOffer]
    public let cancelSurvey: RedchurnCancelSurvey?
    public let copies: RedchurnInAppCopies

    public func workflow(for flow: RedchurnFlow) -> RedchurnWorkflow? {
        workflows.first(where: { $0.flow == flow })
    }

    public func isFlowInAppEnabled(_ flow: RedchurnFlow) -> Bool {
        guard let workflow = workflow(for: flow) else { return false }
        return workflow.enabled && workflow.inAppEnabled
    }
}

// MARK: - Prompts

public struct RedchurnPrompt: Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case cancelSave = "cancel_save"
        case billingRecovery = "billing_recovery"
        case winBack = "win_back"
    }

    public let flow: RedchurnFlow
    public let kind: Kind
    public let title: String
    public let message: String
    public let ctaLabel: String?
    public let ctaUrl: String?
    public let offers: [RedchurnCancelOffer]?
}

// MARK: - Cancel session (client-side construct)

public struct RedchurnCancelSession: Sendable {
    public let sessionId: String
    public let step: RedchurnCancelFlowStep
    public let title: String
    public let message: String
    public let declineLabel: String
    public let offers: [RedchurnCancelOffer]
    public let surveyReasons: [RedchurnCancelSurveyReason]?
    public let selectedReasonKey: String?

    public init(
        sessionId: String,
        step: RedchurnCancelFlowStep,
        title: String,
        message: String,
        declineLabel: String,
        offers: [RedchurnCancelOffer],
        surveyReasons: [RedchurnCancelSurveyReason]? = nil,
        selectedReasonKey: String? = nil
    ) {
        self.sessionId = sessionId
        self.step = step
        self.title = title
        self.message = message
        self.declineLabel = declineLabel
        self.offers = offers
        self.surveyReasons = surveyReasons
        self.selectedReasonKey = selectedReasonKey
    }
}

public enum RedchurnCancelOutcome: Sendable {
    case accepted(offer: RedchurnResolvedCancelOffer, metadata: [String: RedchurnJSONValue]?)
    case declined(metadata: [String: RedchurnJSONValue]?)
}

/// Offer resolved at accept time — includes selected pause duration when relevant.
public struct RedchurnResolvedCancelOffer: Sendable {
    public let offerKey: RedchurnCancelOfferKey
    public let label: String
    public let helper: String
    public let config: [String: RedchurnJSONValue]
    public let pauseMonths: Int?
    public let reasonKey: String?
    public let sessionId: String?

    public init(
        offerKey: RedchurnCancelOfferKey,
        label: String,
        helper: String,
        config: [String: RedchurnJSONValue],
        pauseMonths: Int? = nil,
        reasonKey: String? = nil,
        sessionId: String? = nil
    ) {
        self.offerKey = offerKey
        self.label = label
        self.helper = helper
        self.config = config
        self.pauseMonths = pauseMonths
        self.reasonKey = reasonKey
        self.sessionId = sessionId
    }
}

// MARK: - Recovery / win-back state

public struct RedchurnRecoveryPromptState: Sendable, Equatable {
    public let visible: Bool
    public let title: String
    public let message: String
    public let ctaLabel: String?
    public let ctaUrl: String?
    public let dismissLabel: String?

    public static let empty = RedchurnRecoveryPromptState(
        visible: false, title: "", message: "", ctaLabel: nil, ctaUrl: nil, dismissLabel: nil
    )

    public init(
        visible: Bool,
        title: String,
        message: String,
        ctaLabel: String?,
        ctaUrl: String?,
        dismissLabel: String? = nil
    ) {
        self.visible = visible
        self.title = title
        self.message = message
        self.ctaLabel = ctaLabel
        self.ctaUrl = ctaUrl
        self.dismissLabel = dismissLabel
    }
}

// MARK: - Events / outcomes payload

public enum RedchurnEventType: String, Codable, Sendable {
    case appOpen = "APP_OPEN"
    case cancelSession = "CANCEL_SESSION"
    case promptShown = "PROMPT_SHOWN"
    case promptDismissed = "PROMPT_DISMISSED"
}

public struct RedchurnEventPayload: Codable, Sendable {
    public let type: RedchurnEventType
    public let rcAppUserId: String
    public let metadata: [String: RedchurnJSONValue]?
}

public enum RedchurnOutcome: String, Codable, Sendable {
    case saved
    case declined
    case dismissed
}

public struct RedchurnOutcomePayload: Codable, Sendable {
    public let flow: RedchurnFlow
    public let rcAppUserId: String
    public let outcome: RedchurnOutcome
    public let offerKey: RedchurnCancelOfferKey?
    public let metadata: [String: RedchurnJSONValue]?
}

// MARK: - JSON value

/// Codable wrapper for arbitrary JSON values found in metadata / offer config.
public enum RedchurnJSONValue: Codable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null
    case array([RedchurnJSONValue])
    case object([String: RedchurnJSONValue])

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() { self = .null; return }
        if let value = try? container.decode(Bool.self) { self = .bool(value); return }
        if let value = try? container.decode(Int.self) { self = .int(value); return }
        if let value = try? container.decode(Double.self) { self = .double(value); return }
        if let value = try? container.decode(String.self) { self = .string(value); return }
        if let value = try? container.decode([RedchurnJSONValue].self) { self = .array(value); return }
        if let value = try? container.decode([String: RedchurnJSONValue].self) {
            self = .object(value); return
        }
        self = .null
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .int(let value): try container.encode(value)
        case .double(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}
