import Foundation
import Combine

/// View model for the win-back prompt.
@MainActor
public final class RedchurnWinBackController: ObservableObject {

    @Published public private(set) var state: RedchurnRecoveryPromptState = .empty
    @Published public private(set) var checked: Bool = false

    public var visible: Bool { state.visible }
    public var title: String { state.title }
    public var message: String { state.message }
    public var ctaLabel: String? { state.ctaLabel }
    public var ctaUrl: String? { state.ctaUrl }
    public var dismissLabel: String { state.dismissLabel ?? "Not now" }
    public var style: RedchurnInAppStyle { redchurn.winBackStyle }

    private let redchurn: Redchurn
    private let rcAppUserId: String
    private let tracker = PromptKeyTracker()

    public init(rcAppUserId: String, redchurn: Redchurn = .shared, autoCheck: Bool = true) {
        self.rcAppUserId = rcAppUserId
        self.redchurn = redchurn

        if autoCheck {
            Task { [weak self] in await self?.check() }
        }
    }

    public func check() async {
        guard !rcAppUserId.isEmpty else {
            state = .empty
            checked = true
            return
        }
        guard redchurn.ready else { return }
        guard redchurn.isFlowInAppEnabled(.winBack) else {
            state = .empty
            checked = true
            await redchurn.cancelNotifications(flow: .winBack, rcAppUserId: rcAppUserId)
            return
        }

        let prompts = await redchurn.fetchPrompts(rcAppUserId: rcAppUserId)
        guard let prompt = prompts.first(where: { $0.flow == .winBack }) else {
            state = .empty
            checked = true
            await redchurn.cancelNotifications(flow: .winBack, rcAppUserId: rcAppUserId)
            return
        }

        await redchurn.syncNotifications(flow: .winBack, rcAppUserId: rcAppUserId, eligible: true)

        state = .init(
            visible: true,
            title: prompt.title,
            message: prompt.message,
            ctaLabel: prompt.ctaLabel,
            ctaUrl: prompt.ctaUrl,
            dismissLabel: redchurn.remoteConfig?.copies.winBack.dismissLabel ?? "Not now"
        )
        checked = true

        if tracker.shouldFire(
            rcAppUserId: rcAppUserId,
            title: prompt.title,
            message: prompt.message
        ) {
            let userId = rcAppUserId
            Task { [redchurn] in
                await redchurn.fireEvent(.init(
                    type: .promptShown,
                    rcAppUserId: userId,
                    metadata: ["flow": .string(RedchurnFlow.winBack.rawValue)]
                ))
            }
        }
    }

    public func dismiss() async {
        if !rcAppUserId.isEmpty {
            await redchurn.fireEvent(.init(
                type: .promptDismissed,
                rcAppUserId: rcAppUserId,
                metadata: ["flow": .string(RedchurnFlow.winBack.rawValue)]
            ))
        }
        state = .empty
        tracker.reset()
    }

    @discardableResult
    public func markReactivated() async -> Bool {
        guard !rcAppUserId.isEmpty else { return false }
        let ok = await redchurn.recordOutcome(.init(
            flow: .winBack,
            rcAppUserId: rcAppUserId,
            outcome: .saved,
            offerKey: nil,
            metadata: nil
        ))
        state = .empty
        tracker.reset()
        await redchurn.cancelNotifications(flow: .winBack, rcAppUserId: rcAppUserId)
        return ok
    }
}
