import Foundation

public extension Notification.Name {
    /// Posted when the user opens a Redchurn local notification.
    /// `object` is a `RedchurnFlow` (`.billingRecovery` or `.winBack`).
    static let redchurnDidOpenFromNotification = Notification.Name("RedchurnDidOpenFromNotification")
}

public enum RedchurnNotificationRouting {
    /// Parse a Redchurn notification payload. Returns `nil` for unrelated notifications.
    public static func flow(from userInfo: [AnyHashable: Any]) -> RedchurnFlow? {
        guard userInfo["redchurn"] != nil else { return nil }
        guard let raw = userInfo["flow"] as? String else { return nil }
        guard let flow = RedchurnFlow(rawValue: raw) else { return nil }
        switch flow {
        case .billingRecovery, .winBack:
            return flow
        case .cancelSave:
            return nil
        }
    }

    /// Call from `userNotificationCenter(_:didReceive:withCompletionHandler:)`.
    /// Posts ``Notification.Name/redchurnDidOpenFromNotification`` when handled.
    @discardableResult
    public static func handleNotificationResponse(userInfo: [AnyHashable: Any]) -> RedchurnFlow? {
        guard let flow = flow(from: userInfo) else { return nil }
        NotificationCenter.default.post(name: .redchurnDidOpenFromNotification, object: flow)
        return flow
    }
}
