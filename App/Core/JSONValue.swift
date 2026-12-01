import Foundation

enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case int(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    var object: [String: JSONValue]? {
        if case let .object(value) = self {
            return value
        }
        return nil
    }

    var array: [JSONValue]? {
        if case let .array(value) = self {
            return value
        }
        return nil
    }

    static func parse(data: Data) throws -> JSONValue {
        let raw = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        return try convert(raw)
    }

    func data() throws -> Data {
        try JSONSerialization.data(withJSONObject: foundationObject(), options: [.prettyPrinted, .sortedKeys])
    }

    private static func convert(_ raw: Any) throws -> JSONValue {
        if raw is NSNull {
            return .null
        }
        if let value = raw as? NSNumber {
            if CFGetTypeID(value) == CFBooleanGetTypeID() {
                return .bool(value.boolValue)
            }
            return number(value)
        }
        if let value = raw as? String {
            return .string(value)
        }
        if let value = raw as? [Any] {
            return try .array(value.map(convert))
        }
        if let value = raw as? [String: Any] {
            return try .object(value.mapValues(convert))
        }
        throw FolioError.invalidDocument
    }

    private static func number(_ value: NSNumber) -> JSONValue {
        let text = value.stringValue
        if text.contains(".") || text.contains("e") || text.contains("E") {
            return .double(value.doubleValue)
        }
        return .int(value.int64Value)
    }

    private func foundationObject() -> Any {
        switch self {
        case .null:
            NSNull()
        case let .bool(value):
            value
        case let .int(value):
            NSNumber(value: value)
        case let .double(value):
            NSNumber(value: value)
        case let .string(value):
            value
        case let .array(value):
            value.map { $0.foundationObject() }
        case let .object(value):
            value.mapValues { $0.foundationObject() }
        }
    }
}
