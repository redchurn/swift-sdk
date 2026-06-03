import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Watches `UIApplication.didBecomeActiveNotification` and forwards a debounced
/// "foreground" signal to its delegate. No-op on platforms without UIKit.
@MainActor
final class RedchurnLifecycleObserver {
    private var observer: NSObjectProtocol?
    private var lastFiredAt: Date = .distantPast
    private let debounce: TimeInterval
    private let onForeground: @MainActor () -> Void

    init(
        debounce: TimeInterval = RedchurnConstants.appStateForegroundDebounce,
        onForeground: @escaping @MainActor () -> Void
    ) {
        self.debounce = debounce
        self.onForeground = onForeground
    }

    func start() {
        #if canImport(UIKit)
        observer = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self else { return }
            Task { @MainActor in
                self.fireIfNotDebounced()
            }
        }
        #endif
    }

    func stop() {
        if let observer {
            NotificationCenter.default.removeObserver(observer)
            self.observer = nil
        }
    }

    /// Fires a foreground heartbeat immediately, ignoring debounce.
    /// Useful at boot time to send the initial `APP_OPEN`.
    func fireImmediate() {
        lastFiredAt = Date()
        onForeground()
    }

    private func fireIfNotDebounced() {
        let now = Date()
        if now.timeIntervalSince(lastFiredAt) < debounce { return }
        lastFiredAt = now
        onForeground()
    }
}
