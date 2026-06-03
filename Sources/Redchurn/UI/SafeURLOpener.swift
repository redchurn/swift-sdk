import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Opens an external URL with the equivalent of `canOpenURL` + `openURL`, never throwing.
@MainActor
public enum RedchurnURLOpener {
    /// Returns `true` if the URL opened. Always non-throwing.
    @discardableResult
    public static func open(_ urlString: String?) async -> Bool {
        guard let urlString, !urlString.isEmpty,
              let url = URL(string: urlString) else { return false }
        return await open(url)
    }

    @discardableResult
    public static func open(_ url: URL) async -> Bool {
        #if canImport(UIKit) && !os(watchOS)
        guard UIApplication.shared.canOpenURL(url) else { return false }
        return await withCheckedContinuation { continuation in
            UIApplication.shared.open(url, options: [:]) { success in
                continuation.resume(returning: success)
            }
        }
        #else
        return false
        #endif
    }
}
