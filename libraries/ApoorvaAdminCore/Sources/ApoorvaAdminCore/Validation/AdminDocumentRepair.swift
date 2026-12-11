//
//  AdminDocumentRepair.swift
//  ApoorvaAdminCore
//

import Foundation

/// One proposed correction for a document, built from `AdminDocumentValidator`'s findings. Nothing is written until
/// the edits go through the normal plan → diff → reason → commit flow.
public struct AdminSuggestedFix: Identifiable, Sendable, Equatable {
    public let id: String
    public let title: String
    public let detail: String
    public let edits: [AdminFieldEdit]
}

public enum AdminDocumentRepair {
    /// Numbers above this are epoch milliseconds, not seconds (same cut-off as the validator).
    private static let millisecondThreshold = 1e11

    /// Fixes that are safe to derive from the document alone. Problems that need a human decision (an unknown enum
    /// value, a missing required name) get no suggestion; the validator still reports them.
    public static func suggestions(for document: AdminDocument) -> [AdminSuggestedFix] {
        guard let schema = AdminSchemas.schema(for: document.collectionName) else { return [] }
        var fixes: [AdminSuggestedFix] = []

        for rule in schema.rules {
            guard let value = document.fields[rule.name], let fix = typeFix(rule: rule, value: value) else { continue }
            fixes.append(fix)
        }
        if document.collectionName == "users", let fix = membershipFix(document) { fixes.append(fix) }
        return fixes
    }

    // MARK: Private

    private static func typeFix(rule: AdminFieldRule, value: AdminFieldValue) -> AdminSuggestedFix? {
        switch value {
        case .string(let text) where rule.types.contains(.timestamp) && !rule.types.contains(.string):
            guard let converted = try? AdminFieldValue.parse(text, as: .timestamp) else { return nil }
            return fix(rule.name, "Convert \(rule.name) to a timestamp",
                       "It's stored as the text “\(text)”; the apps expect a Firestore timestamp.", converted)
        case .string(let text) where rule.types.isSubset(of: AdminFieldRule.number):
            let trimmed = text.trimmingCharacters(in: .whitespaces)
            if rule.types.contains(.int), let whole = Int(trimmed) {
                return fix(rule.name, "Convert \(rule.name) to a number", "It's stored as the text “\(text)”.", .int(whole))
            }
            guard let number = Double(trimmed), number.isFinite else { return nil }
            return fix(rule.name, "Convert \(rule.name) to a number", "It's stored as the text “\(text)”.", .double(number))
        case .int(let number) where rule.seconds && abs(Double(number)) > millisecondThreshold:
            return fix(rule.name, "Convert \(rule.name) from milliseconds to seconds",
                       "\(number) is an epoch in milliseconds; the apps write seconds.", .double(Double(number) / 1000))
        case .double(let number) where rule.seconds && abs(number) > millisecondThreshold:
            return fix(rule.name, "Convert \(rule.name) from milliseconds to seconds",
                       "\(number) is an epoch in milliseconds; the apps write seconds.", .double(number / 1000))
        default:
            return nil
        }
    }

    /// `assignedOrgs` lists the user's orgs but `assignedOrgIds` (which membership queries and the Memberships screen
    /// read) doesn't include them all. Only added ids are suggested, so no existing membership is dropped.
    private static func membershipFix(_ document: AdminDocument) -> AdminSuggestedFix? {
        guard case .array(let orgs)? = document.fields["assignedOrgs"], !orgs.isEmpty else { return nil }
        let snapshotIds: [String] = orgs.compactMap { value in
            if case .map(let map) = value, case .string(let id)? = map["orgId"] { return id }
            return nil
        }
        var current: [AdminFieldValue] = []
        if case .array(let items)? = document.fields["assignedOrgIds"] { current = items }
        let existing = Set(current.compactMap { item -> String? in
            if case .string(let id) = item { return id }
            return nil
        })
        let missing = snapshotIds.filter { !existing.contains($0) }
        guard !missing.isEmpty else { return nil }
        let merged = current + missing.map(AdminFieldValue.string)
        return fix("assignedOrgIds", "Add \(missing.count) missing org id\(missing.count == 1 ? "" : "s") to assignedOrgIds",
                   "assignedOrgs lists \(missing.joined(separator: ", ")) but assignedOrgIds doesn't, so membership "
                       + "queries miss this user.", .array(merged))
    }

    private static func fix(_ field: String, _ title: String, _ detail: String, _ value: AdminFieldValue) -> AdminSuggestedFix {
        AdminSuggestedFix(id: field, title: title, detail: detail, edits: [AdminFieldEdit(field: field, value: value)])
    }
}
