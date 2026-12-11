//
//  AdminDocumentValidator.swift
//  ApoorvaAdminCore
//

import Foundation

/// What's wrong with one document, for the Data Browser to show in red.
public struct AdminDocumentIssues: Sendable, Equatable {
    /// Top-level field name → message. Problems inside an array or map are joined onto the field that holds them.
    public var fields: [String: String] = [:]
    /// Required fields the document doesn't have at all: field name → expected type.
    public var missing: [String: String] = [:]
    /// Problems with the document as a whole (id, cross-field consistency).
    public var document: [String] = []

    public var isValid: Bool { fields.isEmpty && missing.isEmpty && document.isEmpty }
    public var count: Int { fields.count + missing.count + document.count }

    /// One line for a tooltip.
    public var summary: String {
        (document + fields.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }
            + missing.sorted { $0.key < $1.key }.map { "\($0.key) is missing" }).joined(separator: "\n")
    }

    public static let none = AdminDocumentIssues()
}

public enum AdminDocumentValidator {
    /// Numbers above this are epoch milliseconds, not seconds (~year 5138 in seconds).
    private static let millisecondThreshold = 1e11

    public static func validate(_ document: AdminDocument) -> AdminDocumentIssues {
        guard let schema = AdminSchemas.schema(for: document.collectionName) else { return .none }
        var issues = AdminDocumentIssues()

        for rule in schema.rules {
            guard let value = document.fields[rule.name] else {
                if rule.required { issues.missing[rule.name] = rule.expected }
                continue
            }
            let problems = check(value, against: rule)
            if !problems.isEmpty { issues.fields[rule.name] = problems.joined(separator: "; ") }
        }
        if let message = schema.idCheck?(document.documentId, document.fields) { issues.document.append(message) }
        issues.document += schema.documentCheck?(document.fields) ?? []
        return issues
    }

    // MARK: Private

    private static func check(_ value: AdminFieldValue, against rule: AdminFieldRule) -> [String] {
        guard let type = value.type, rule.types.contains(type) else {
            return ["Expected \(rule.expected), found \(value.typeName)"]
        }
        switch value {
        case .string(let text):
            if let allowed = rule.allowed {
                let candidate = rule.caseInsensitive ? text.lowercased() : text
                if !allowed.contains(candidate) { return ["“\(text)” isn't one of \(allowed.sorted().joined(separator: ", "))"] }
            }
        case .int, .double:
            guard let number = number(of: value) else { return [] }
            if !number.isFinite { return ["Not a finite number"] }
            if rule.integer, number != number.rounded() { return ["\(number) isn't a whole number"] }
            if rule.seconds, abs(number) > millisecondThreshold { return ["Looks like milliseconds; the apps write seconds"] }
        case .array(let items):
            guard !rule.elements.isEmpty else { return [] }
            return items.enumerated().flatMap { index, item in
                checkMap(item, rules: rule.elements, label: "[\(index)]")
            }
        case .map(let entries):
            var problems: [String] = []
            if let keys = rule.mapKeys {
                for (key, entry) in entries.sorted(by: { $0.key < $1.key }) {
                    if !keys.contains(key) {
                        problems.append("Unknown key “\(key)”")
                    } else if number(of: entry) == nil {
                        problems.append("\(key) should be a number, found \(entry.typeName)")
                    }
                }
            }
            if !rule.elements.isEmpty { problems += checkMap(value, rules: rule.elements, label: "") }
            return problems
        default:
            break
        }
        return []
    }

    private static func checkMap(_ value: AdminFieldValue, rules: [AdminFieldRule], label: String) -> [String] {
        guard case .map(let entries) = value else { return ["\(label) should be a map, found \(value.typeName)"] }
        var problems: [String] = []
        for rule in rules {
            guard let entry = entries[rule.name] else {
                if rule.required { problems.append("\(label).\(rule.name) is missing") }
                continue
            }
            problems += check(entry, against: rule).map { "\(label).\(rule.name): \($0)" }
        }
        return problems
    }

    private static func number(of value: AdminFieldValue) -> Double? {
        switch value {
        case .int(let number): Double(number)
        case .double(let number): number
        default: nil
        }
    }
}

public extension AdminDocument {
    /// The collection this document lives in: the second-to-last path component.
    var collectionName: String {
        let parts = path.split(separator: "/")
        return parts.count >= 2 ? String(parts[parts.count - 2]) : ""
    }

    var issues: AdminDocumentIssues { AdminDocumentValidator.validate(self) }
}
