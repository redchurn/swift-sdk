import Foundation

/// Tiny helper to dedupe `PROMPT_SHOWN` events for the same prompt instance.
/// A prompt is identified by `(rcAppUserId, title, message)`.
@MainActor
final class PromptKeyTracker {
    private var lastKey: String?

    func shouldFire(rcAppUserId: String, title: String, message: String) -> Bool {
        let key = "\(rcAppUserId)::\(title)::\(message)"
        if key == lastKey { return false }
        lastKey = key
        return true
    }

    func reset() {
        lastKey = nil
    }
}
