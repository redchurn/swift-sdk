import Foundation

enum RedchurnNotificationSchedule {
    private static let immediateLead: TimeInterval = 5

    static func parseSendTimeUtc(_ raw: String?) -> (hour: Int, minute: Int) {
        let value = (raw ?? "09:00").trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = value.split(separator: ":")
        guard parts.count == 2,
              let hour = Int(parts[0]), (0...23).contains(hour),
              let minute = Int(parts[1]), (0...59).contains(minute) else {
            return (9, 0)
        }
        return (hour, minute)
    }

    static func snapToSendTimeUtc(base: Date, sendTimeUtc: String?) -> Date {
        let (hour, minute) = parseSendTimeUtc(sendTimeUtc)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!

        var components = calendar.dateComponents(in: TimeZone(secondsFromGMT: 0)!, from: base)
        components.hour = hour
        components.minute = minute
        components.second = 0

        let snapped = calendar.date(from: components) ?? base
        if snapped < base {
            return calendar.date(byAdding: .day, value: 1, to: snapped) ?? snapped
        }
        return snapped
    }

    static func computeFireDate(
        anchor: Date,
        delayHours: Int,
        sendTimeUtc: String?,
        now: Date = Date()
    ) -> Date {
        if delayHours <= 0 {
            return now.addingTimeInterval(immediateLead)
        }

        let afterDelay = anchor.addingTimeInterval(TimeInterval(delayHours * 3600))
        let fire = snapToSendTimeUtc(base: afterDelay, sendTimeUtc: sendTimeUtc)
        if fire <= now {
            return now.addingTimeInterval(immediateLead)
        }
        return fire
    }

    static func buildNotificationId(appId: String, flow: RedchurnFlow, stepKey: String, rcAppUserId: String) -> String {
        let raw = "rcn_\(appId):\(flow.rawValue):\(stepKey):\(rcAppUserId)"
        let sanitized = raw.replacingOccurrences(of: #"[^a-zA-Z0-9:_-]"#, with: "_", options: .regularExpression)
        return String(sanitized.prefix(120))
    }

    static func buildSignature(_ notifications: [RedchurnPushNotificationCopy]) -> String {
        notifications
            .filter { $0.isEnabled && !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map { "\($0.stepKey)|\($0.delayHours)|\($0.sendTimeUtc ?? "09:00")|\($0.title)|\($0.message)" }
            .joined(separator: "\n")
    }

    struct Plan: Sendable {
        let notificationId: String
        let stepKey: String
        let title: String
        let body: String
        let fireAt: Date
        let flow: RedchurnFlow
    }

    static func planNotifications(
        appId: String,
        flow: RedchurnFlow,
        rcAppUserId: String,
        anchor: Date,
        notifications: [RedchurnPushNotificationCopy],
        now: Date = Date()
    ) -> [Plan] {
        notifications
            .filter {
                $0.isEnabled &&
                !$0.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !$0.message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            .map { row in
                Plan(
                    notificationId: buildNotificationId(
                        appId: appId,
                        flow: flow,
                        stepKey: row.stepKey,
                        rcAppUserId: rcAppUserId
                    ),
                    stepKey: row.stepKey,
                    title: row.title.trimmingCharacters(in: .whitespacesAndNewlines),
                    body: row.message.trimmingCharacters(in: .whitespacesAndNewlines),
                    fireAt: computeFireDate(
                        anchor: anchor,
                        delayHours: row.delayHours,
                        sendTimeUtc: row.sendTimeUtc,
                        now: now
                    ),
                    flow: flow
                )
            }
    }
}
