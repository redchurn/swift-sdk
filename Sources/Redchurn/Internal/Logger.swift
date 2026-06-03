import Foundation

struct RedchurnLogger: Sendable {
    let debug: Bool
    let onError: (@Sendable (RedchurnError) -> Void)?

    init(debug: Bool, onError: (@Sendable (RedchurnError) -> Void)?) {
        self.debug = debug
        self.onError = onError
    }

    func log(_ message: @autoclosure () -> String) {
        guard debug else { return }
        print("[Redchurn SDK] \(message())")
    }

    func report(_ error: RedchurnError) {
        if debug {
            print("[Redchurn SDK] \(error.code.rawValue) — \(error.message)")
        }
        onError?(error)
    }
}
