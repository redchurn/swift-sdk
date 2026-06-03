import Foundation
import Combine

/// Reason returned to your app when ``RedchurnCancelFlowController/interceptCancel()``
/// declines to show a save sheet.
public enum RedchurnCancelInterceptReason: Sendable {
    case noUser
    case notReady
    case flowDisabled
    case noOffers
    case alreadyOpen
}

@MainActor
public final class RedchurnCancelFlowController: ObservableObject {

    @Published public private(set) var isVisible: Bool = false
    @Published public private(set) var session: RedchurnCancelSession?
    @Published public private(set) var busy: Bool = false

    public var ready: Bool { redchurn.ready }
    public var offers: [RedchurnCancelOffer] { redchurn.cancelOffers }
    public var style: RedchurnInAppStyle { redchurn.cancelSaveStyle }

    private let redchurn: Redchurn
    private let rcAppUserId: String
    private let titleOverride: String?
    private let messageOverride: String?
    private let declineLabelOverride: String?
    private let onUnavailable: ((RedchurnCancelInterceptReason) -> Void)?
    private let onOfferAccepted: ((RedchurnResolvedCancelOffer) async throws -> Void)?

    public init(
        rcAppUserId: String,
        redchurn: Redchurn = .shared,
        titleOverride: String? = nil,
        messageOverride: String? = nil,
        declineLabelOverride: String? = nil,
        onUnavailable: ((RedchurnCancelInterceptReason) -> Void)? = nil,
        onOfferAccepted: ((RedchurnResolvedCancelOffer) async throws -> Void)? = nil
    ) {
        self.rcAppUserId = rcAppUserId
        self.redchurn = redchurn
        self.titleOverride = titleOverride
        self.messageOverride = messageOverride
        self.declineLabelOverride = declineLabelOverride
        self.onUnavailable = onUnavailable
        self.onOfferAccepted = onOfferAccepted
    }

    @discardableResult
    public func interceptCancel() async -> Bool {
        if rcAppUserId.isEmpty {
            notify(.noUser)
            return false
        }

        if isVisible {
            notify(.alreadyOpen)
            return true
        }

        if !redchurn.ready {
            notify(.notReady)
            return false
        }

        if !redchurn.isFlowInAppEnabled(.cancelSave) {
            notify(.flowDisabled)
            return false
        }

        let availableOffers = redchurn.cancelOffers
        let surveyReasons = redchurn.cancelSurveyReasons
        let hasSurvey = !surveyReasons.isEmpty

        if !hasSurvey && availableOffers.isEmpty {
            notify(.noOffers)
            return false
        }

        let copy = redchurn.cancelSaveCopy
        let resolvedTitle = titleOverride ?? copy.title
        let resolvedMessage = messageOverride ?? copy.message
        let resolvedDeclineLabel = declineLabelOverride ?? copy.declineLabel
        let surveyCopy = redchurn.remoteConfig?.cancelSurvey

        let nextSession: RedchurnCancelSession
        if hasSurvey {
            nextSession = RedchurnCancelSession(
                sessionId: Self.randomSessionId(),
                step: .survey,
                title: surveyCopy?.title ?? "Why are you cancelling?",
                message: surveyCopy?.message ?? "",
                declineLabel: resolvedDeclineLabel,
                offers: [],
                surveyReasons: surveyReasons
            )
        } else {
            nextSession = RedchurnCancelSession(
                sessionId: Self.randomSessionId(),
                step: .offers,
                title: resolvedTitle,
                message: resolvedMessage,
                declineLabel: resolvedDeclineLabel,
                offers: availableOffers
            )
        }

        session = nextSession
        isVisible = true

        let sessionId = nextSession.sessionId
        Task {
            await redchurn.fireEvent(.init(
                type: .cancelSession,
                rcAppUserId: rcAppUserId,
                metadata: ["sessionId": .string(sessionId)]
            ))
        }
        Task {
            await redchurn.fireEvent(.init(
                type: .promptShown,
                rcAppUserId: rcAppUserId,
                metadata: [
                    "flow": .string(RedchurnFlow.cancelSave.rawValue),
                    "sessionId": .string(sessionId)
                ]
            ))
        }

        return true
    }

    public func selectSurveyReason(_ reasonKey: String) {
        guard var current = session, current.step == .survey else { return }
        guard let reason = current.surveyReasons?.first(where: { $0.reasonKey == reasonKey }) else {
            return
        }

        let copy = redchurn.cancelSaveCopy
        let resolvedTitle = titleOverride ?? copy.title
        let resolvedMessage = messageOverride ?? copy.message
        let nextOffers = offersForReason(reason, from: redchurn.cancelOffers)

        if nextOffers.isEmpty {
            notify(.noOffers)
            dismiss()
            return
        }

        current = RedchurnCancelSession(
            sessionId: current.sessionId,
            step: .offers,
            title: reason.offersTitle.isEmpty ? resolvedTitle : reason.offersTitle,
            message: reason.offersMessage.isEmpty ? resolvedMessage : reason.offersMessage,
            declineLabel: current.declineLabel,
            offers: nextOffers,
            surveyReasons: current.surveyReasons,
            selectedReasonKey: reasonKey
        )
        session = current
    }

    public func handleOutcome(_ outcome: RedchurnCancelOutcome) async {
        guard !rcAppUserId.isEmpty else {
            dismiss()
            return
        }

        busy = true
        let sessionId = session?.sessionId
        var reasonMetadata: [String: RedchurnJSONValue] = [:]
        if let selectedReasonKey = session?.selectedReasonKey {
            reasonMetadata["reasonKey"] = .string(selectedReasonKey)
        }

        switch outcome {
        case .accepted(let resolvedOffer, let metadata):
            guard let onOfferAccepted else {
                busy = false
                return
            }

            do {
                try await onOfferAccepted(resolvedOffer)
            } catch {
                busy = false
                return
            }

            var meta = metadata ?? [:]
            if let sessionId { meta["sessionId"] = .string(sessionId) }
            for (key, value) in reasonMetadata { meta[key] = value }
            meta["offerKey"] = .string(resolvedOffer.offerKey.rawValue)
            meta["label"] = .string(resolvedOffer.label)
            meta["config"] = .object(resolvedOffer.config)
            if let pauseMonths = resolvedOffer.pauseMonths {
                meta["pauseMonths"] = .int(pauseMonths)
            }
            if let reasonKey = resolvedOffer.reasonKey {
                meta["reasonKey"] = .string(reasonKey)
            }

            await redchurn.recordOutcome(.init(
                flow: .cancelSave,
                rcAppUserId: rcAppUserId,
                outcome: .saved,
                offerKey: resolvedOffer.offerKey,
                metadata: meta
            ))

            busy = false
            dismiss()
        case .declined(let metadata):
            var meta = metadata ?? [:]
            if let sessionId { meta["sessionId"] = .string(sessionId) }
            for (key, value) in reasonMetadata { meta[key] = value }
            await redchurn.recordOutcome(.init(
                flow: .cancelSave,
                rcAppUserId: rcAppUserId,
                outcome: .declined,
                offerKey: nil,
                metadata: meta
            ))
            await redchurn.fireEvent(.init(
                type: .promptDismissed,
                rcAppUserId: rcAppUserId,
                metadata: [
                    "flow": .string(RedchurnFlow.cancelSave.rawValue),
                    "sessionId": sessionId.map { .string($0) } ?? .null
                ]
            ))

            busy = false
            dismiss()
        }

    public func resolveOffer(
        offerKey: RedchurnCancelOfferKey,
        pauseMonths: Int? = nil
    ) -> RedchurnResolvedCancelOffer? {
        let sourceOffers = session?.offers.isEmpty == false ? session!.offers : redchurn.cancelOffers
        guard let match = sourceOffers.first(where: { $0.offerKey == offerKey }) else { return nil }

        var resolvedPauseMonths = pauseMonths
        if offerKey == .pause, resolvedPauseMonths == nil {
            if let months = pauseMonthsFromConfig(match.config), months.count == 1 {
                resolvedPauseMonths = months[0]
            }
        }

        return RedchurnResolvedCancelOffer(
            offerKey: match.offerKey,
            label: match.label,
            helper: match.helper,
            config: match.config,
            pauseMonths: resolvedPauseMonths,
            reasonKey: session?.selectedReasonKey,
            sessionId: session?.sessionId
        )
    }

    public func dismiss() {
        isVisible = false
        session = nil
    }

    private func notify(_ reason: RedchurnCancelInterceptReason) {
        onUnavailable?(reason)
    }

    private func offersForReason(
        _ reason: RedchurnCancelSurveyReason,
        from offers: [RedchurnCancelOffer]
    ) -> [RedchurnCancelOffer] {
        if reason.offerKeys.isEmpty { return offers }
        return offers.filter { reason.offerKeys.contains($0.offerKey) }
    }

    private func pauseMonthsFromConfig(_ config: [String: RedchurnJSONValue]) -> [Int]? {
        guard case .array(let values) = config["months"] else { return nil }
        return values.compactMap { value in
            if case .int(let month) = value { return month }
            if case .double(let month) = value { return Int(month) }
            return nil
        }
    }

    private static func randomSessionId() -> String {
        let ts = Int(Date().timeIntervalSince1970 * 1000)
        let random = String(UUID().uuidString.prefix(8)).lowercased()
        return "rcs_\(ts)_\(random)"
    }
}
