import Foundation
import Redchurn

// Lightweight, pure accessors over the dashboard-provided offer config
// (`[String: RedchurnJSONValue]`). No StoreKit import here so this stays unit
// testable on any platform.

extension RedchurnJSONValue {
    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var intValue: Int? {
        switch self {
        case .int(let value): return value
        case .double(let value): return Int(value)
        case .string(let value): return Int(value)
        default: return nil
        }
    }

    public var boolValue: Bool? {
        if case .bool(let value) = self { return value }
        return nil
    }

    public var arrayValue: [RedchurnJSONValue]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var objectValue: [String: RedchurnJSONValue]? {
        if case .object(let value) = self { return value }
        return nil
    }
}

extension Dictionary where Key == String, Value == RedchurnJSONValue {
    func string(_ key: String) -> String? { self[key]?.stringValue }
    func int(_ key: String) -> Int? { self[key]?.intValue }
    func bool(_ key: String) -> Bool? { self[key]?.boolValue }
    func array(_ key: String) -> [RedchurnJSONValue]? { self[key]?.arrayValue }
}
