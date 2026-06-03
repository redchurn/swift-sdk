import Foundation
import UserNotifications

@MainActor
final class RedchurnNotificationCoordinator {
    static let shared = RedchurnNotificationCoordinator()

    private let defaults = UserDefaults.standard
    private var inFlight: [String: Task<RedchurnNotificationSyncResult, Never>] = [:]

    struct RedchurnNotificationSyncResult: Sendable {
        let flow: RedchurnFlow
        let eligible: Bool
        let scheduled: Int
        let permissionGranted: Bool
        let skipped: Bool
    }

    func syncFlow(
        flow: RedchurnFlow,
        rcAppUserId: String,
        eligible: Bool,
        remoteConfig: RedchurnRemoteConfig?,
        appName: String?,
        enabled: Bool = true
    ) async -> RedchurnNotificationSyncResult {
        let key = "\(flow.rawValue)::\(rcAppUserId)"
        if let existing = inFlight[key] {
            return await existing.value
        }

        let task = Task { @MainActor in
            await self.runSync(
                flow: flow,
                rcAppUserId: rcAppUserId,
                eligible: eligible,
                remoteConfig: remoteConfig,
                appName: appName,
                enabled: enabled
            )
        }
        inFlight[key] = task
        defer { inFlight[key] = nil }
        return await task.value
    }

    func cancelFlow(flow: RedchurnFlow, rcAppUserId: String, remoteConfig: RedchurnRemoteConfig?) async {
        let notifications = notifications(for: flow, remoteConfig: remoteConfig)
        let ids = notifications.map {
            RedchurnNotificationSchedule.buildNotificationId(
                appId: remoteConfig?.app.id ?? "app",
                flow: flow,
                stepKey: $0.stepKey,
                rcAppUserId: rcAppUserId
            )
        }
        await cancel(ids: ids)
        clearState(flow: flow, rcAppUserId: rcAppUserId)
    }

    func cancelAll(for rcAppUserId: String, remoteConfig: RedchurnRemoteConfig?) async {
        await cancelFlow(flow: .billingRecovery, rcAppUserId: rcAppUserId, remoteConfig: remoteConfig)
        await cancelFlow(flow: .winBack, rcAppUserId: rcAppUserId, remoteConfig: remoteConfig)
    }

    // MARK: - Private

    private func runSync(
        flow: RedchurnFlow,
        rcAppUserId: String,
        eligible: Bool,
        remoteConfig: RedchurnRemoteConfig?,
        appName: String?,
        enabled: Bool
    ) async -> RedchurnNotificationSyncResult {
        if !enabled {
            return .init(flow: flow, eligible: eligible, scheduled: 0, permissionGranted: false, skipped: true)
        }

        guard eligible, let appId = remoteConfig?.app.id else {
            await cancelFlow(flow: flow, rcAppUserId: rcAppUserId, remoteConfig: remoteConfig)
            return .init(flow: flow, eligible: false, scheduled: 0, permissionGranted: false, skipped: false)
        }

        let rows = notifications(for: flow, remoteConfig: remoteConfig)
        let signature = RedchurnNotificationSchedule.buildSignature(rows)
        let sigKey = signatureDefaultsKey(flow: flow, rcAppUserId: rcAppUserId)

        let anchor = getOrCreateAnchor(flow: flow, rcAppUserId: rcAppUserId)
        let plans = RedchurnNotificationSchedule.planNotifications(
            appId: appId,
            flow: flow,
            rcAppUserId: rcAppUserId,
            anchor: anchor,
            notifications: rows
        )

        await cancel(ids: plans.map(\.notificationId))

        guard !plans.isEmpty else {
            defaults.set(signature, forKey: sigKey)
            return .init(flow: flow, eligible: true, scheduled: 0, permissionGranted: false, skipped: false)
        }

        let granted = await requestPermission()
        guard granted else {
            return .init(flow: flow, eligible: true, scheduled: 0, permissionGranted: false, skipped: false)
        }

        var scheduled = 0
        let center = UNUserNotificationCenter.current()
        for plan in plans {
            let content = UNMutableNotificationContent()
            content.title = plan.title
            content.body = plan.body
            content.sound = .default
            content.userInfo = [
                "redchurn": true,
                "flow": plan.flow.rawValue,
                "stepKey": plan.stepKey,
                "appName": appName ?? remoteConfig?.app.name ?? ""
            ]

            let interval = max(plan.fireAt.timeIntervalSinceNow, 1)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            let request = UNNotificationRequest(identifier: plan.notificationId, content: content, trigger: trigger)

            do {
                try await center.add(request)
                scheduled += 1
            } catch {
                continue
            }
        }

        defaults.set(signature, forKey: sigKey)
        return .init(flow: flow, eligible: true, scheduled: scheduled, permissionGranted: true, skipped: false)
    }

    private func notifications(for flow: RedchurnFlow, remoteConfig: RedchurnRemoteConfig?) -> [RedchurnPushNotificationCopy] {
        switch flow {
        case .billingRecovery:
            return remoteConfig?.copies.billingRecovery.notifications ?? []
        case .winBack:
            return remoteConfig?.copies.winBack.notifications ?? []
        case .cancelSave:
            return []
        }
    }

    private func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    private func cancel(ids: [String]) async {
        guard !ids.isEmpty else { return }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }

    private func anchorDefaultsKey(flow: RedchurnFlow, rcAppUserId: String) -> String {
        "redchurn.anchor.\(flow.rawValue).\(rcAppUserId)"
    }

    private func signatureDefaultsKey(flow: RedchurnFlow, rcAppUserId: String) -> String {
        "redchurn.notif_sig.\(flow.rawValue).\(rcAppUserId)"
    }

    private func getOrCreateAnchor(flow: RedchurnFlow, rcAppUserId: String) -> Date {
        let key = anchorDefaultsKey(flow: flow, rcAppUserId: rcAppUserId)
        if let stored = defaults.object(forKey: key) as? Date {
            return stored
        }
        let now = Date()
        defaults.set(now, forKey: key)
        return now
    }

    private func clearState(flow: RedchurnFlow, rcAppUserId: String) {
        defaults.removeObject(forKey: anchorDefaultsKey(flow: flow, rcAppUserId: rcAppUserId))
        defaults.removeObject(forKey: signatureDefaultsKey(flow: flow, rcAppUserId: rcAppUserId))
    }
}
