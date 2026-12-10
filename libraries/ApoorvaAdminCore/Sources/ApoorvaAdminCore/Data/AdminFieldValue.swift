//
//  AdminFieldValue.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// What a Firestore field holds, named by its raw type. Legacy data mixes Timestamp, number and string for the
/// same field, so the type is always shown and never guessed away.
public enum AdminFieldType: String, Sendable, CaseIterable, Identifiable {
    case string, int, double, bool, timestamp, null, array, map

    public var id: String { rawValue }
}

public indirect enum AdminFieldValue: Sendable, Equatable {
    case null
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case timestamp(Date)
    case array([AdminFieldValue])
    case map([String: AdminFieldValue])
    /// GeoPoint, document reference, bytes… shown read-only; a field holding one can't be edited here.
    case unsupported(String)

    // MARK: Reading from Firestore data

    public init(_ value: Any?) {
        if let date = StoreDocument.timestampValue(of: value) {
            self = .timestamp(date)
        } else if let number = value as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .bool(number.boolValue)
            } else if CFNumberIsFloatType(number) {
                self = .double(number.doubleValue)
            } else {
                self = .int(number.intValue)
            }
        } else if let string = value as? String {
            self = .string(string)
        } else if value == nil || value is NSNull {
            self = .null
        } else if let array = value as? [Any] {
            self = .array(array.map(AdminFieldValue.init))
        } else if let map = value as? [String: Any] {
            self = .map(map.mapValues(AdminFieldValue.init))
        } else {
            self = .unsupported(String(describing: value!))
        }
    }

    public var type: AdminFieldType? {
        switch self {
        case .null: .null
        case .bool: .bool
        case .int: .int
        case .double: .double
        case .string: .string
        case .timestamp: .timestamp
        case .array: .array
        case .map: .map
        case .unsupported: nil
        }
    }

    public var typeName: String { type?.rawValue ?? "unsupported" }

    public var isEditable: Bool {
        switch self {
        case .unsupported: false
        case .array(let items): items.allSatisfy(\.isEditable)
        case .map(let items): items.values.allSatisfy(\.isEditable)
        default: true
        }
    }

    // MARK: Writing back

    /// The value to hand to `FirestoreStoring`; nil for unsupported values, which can't be written.
    public var storeValue: Any? {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .int(let value): value
        case .double(let value): value
        case .string(let value): value
        case .timestamp(let value): value
        case .array(let items): items.map { $0.storeValue ?? NSNull() }
        case .map(let items): items.mapValues { $0.storeValue ?? NSNull() }
        case .unsupported: nil
        }
    }

    // MARK: Text

    /// Short one-line form for tables and diffs.
    public var displayText: String {
        let text: String
        switch self {
        case .null: text = "null"
        case .bool(let value): text = value ? "true" : "false"
        case .int(let value): text = String(value)
        case .double(let value): text = String(value)
        case .string(let value): text = value
        case .timestamp(let value): text = Self.string(from: value)
        case .array, .map: text = jsonText(pretty: false)
        case .unsupported(let value): text = value
        }
        return text.count > 300 ? String(text.prefix(300)) + "…" : text
    }

    /// Full text for the editor; round-trips through `parse(_:as:)`.
    public var editableText: String {
        switch self {
        case .null: ""
        case .bool(let value): value ? "true" : "false"
        case .int(let value): String(value)
        case .double(let value): String(value)
        case .string(let value): value
        case .timestamp(let value): Self.string(from: value)
        case .array, .map: jsonText(pretty: true)
        case .unsupported(let value): value
        }
    }

    public static func parse(_ text: String, as type: AdminFieldType) throws -> AdminFieldValue {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch type {
        case .string:
            return .string(text)
        case .null:
            return .null
        case .bool:
            switch trimmed.lowercased() {
            case "true": return .bool(true)
            case "false": return .bool(false)
            default: throw AdminError.invalidValue("Enter true or false.")
            }
        case .int:
            guard let value = Int(trimmed) else { throw AdminError.invalidValue("Enter a whole number.") }
            return .int(value)
        case .double:
            guard let value = Double(trimmed), value.isFinite else { throw AdminError.invalidValue("Enter a number.") }
            return .double(value)
        case .timestamp:
            guard let parsed = date(from: trimmed) else {
                throw AdminError.invalidValue("Enter an ISO 8601 date, e.g. 2026-03-31T19:53:12Z.")
            }
            return .timestamp(parsed)
        case .array, .map:
            guard let data = trimmed.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) else {
                throw AdminError.invalidValue("Enter valid JSON.")
            }
            let value = AdminFieldValue(object)
            guard value.type == type else {
                throw AdminError.invalidValue(type == .array ? "Enter a JSON array." : "Enter a JSON object.")
            }
            return value
        }
    }

    // MARK: Private

    private func jsonText(pretty: Bool) -> String {
        let options: JSONSerialization.WritingOptions = pretty ? [.prettyPrinted, .sortedKeys] : [.sortedKeys]
        guard let object = jsonObject, JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: options) else {
            return String(describing: self)
        }
        return String(decoding: data, as: UTF8.self)
    }

    /// JSON-compatible form; timestamps become ISO 8601 strings.
    private var jsonObject: Any? {
        switch self {
        case .null: NSNull()
        case .bool(let value): value
        case .int(let value): value
        case .double(let value): value.isFinite ? value : String(value)
        case .string(let value): value
        case .timestamp(let value): Self.string(from: value)
        case .array(let items): items.map { $0.jsonObject ?? NSNull() }
        case .map(let items): items.mapValues { $0.jsonObject ?? NSNull() }
        case .unsupported(let value): value
        }
    }

    // Millisecond precision so editing and undo don't lose sub-second timestamps. Built per call: formatters
    // aren't Sendable, so they can't be shared statics under Swift 6.
    private static func string(from date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    private static func date(from text: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text)
    }
}
