//
//  AdminDataService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// A document with every field typed by its raw Firestore type.
public struct AdminDocument: Identifiable, Sendable, Equatable {
    /// Full path, e.g. `organizations/org1/sales/abc`.
    public let path: String
    public let documentId: String
    public let fields: [String: AdminFieldValue]

    public var id: String { path }
    public var fieldNames: [String] { fields.keys.sorted() }
    public var isSoftDeleted: Bool { fields["isDeleted"] == .bool(true) }

    init(path: String, document: StoreDocument) {
        self.path = path
        self.documentId = document.id
        self.fields = document.data.mapValues(AdminFieldValue.init)
    }
}

/// One requested edit: set `field` to `value`, or remove it when `value` is nil.
public struct AdminFieldEdit: Sendable, Equatable {
    public let field: String
    public let value: AdminFieldValue?

    public init(field: String, value: AdminFieldValue?) {
        self.field = field
        self.value = value
    }
}

/// `nil` before = the field was absent; `nil` after = the field is removed.
public struct AdminFieldChange: Sendable, Equatable, Identifiable {
    public let field: String
    public let before: AdminFieldValue?
    public let after: AdminFieldValue?

    public var id: String { field }
}

/// The diff an edit would make, shown before anything is written.
public struct AdminEditPlan: Sendable, Equatable {
    public let documentPath: String
    public let document: AdminDocument
    public let changes: [AdminFieldChange]
    /// `updatedAt` (and the server timestamp) bumped so the apps' delta sync picks the edit up.
    public let bookkeeping: [AdminFieldChange]
    public let touchesServerTimestamp: Bool
}

public final class AdminDataService: Sendable {
    /// Audit-event field holding the typed before/after snapshots used by undo.
    static let undoKey = "undo"

    /// Top-level collections worth browsing (docs/12).
    public static let topLevelCollections = ["users", "invites", "platform", "organizations", "adminAuditEvents"]

    /// Sub-collections of `organizations/{orgId}` (docs/12).
    public static let orgCollections = [
        "attendance", "auditEvents", "cashflow", "categories", "customerLedger", "customerPackages", "customers",
        "dailyCashflowSummaries", "dayCloses", "expenses", "heldBills", "inventory", "orders", "purchases",
        "salaryPayments", "sales", "servicePackages", "settings", "stockMovements", "stores", "supplierLedger",
        "suppliers", "warrantyClaims"
    ]

    private let store: FirestoreStoring
    private let audit: AdminAuditService
    private let gate: AdminWriteGate

    public init(store: FirestoreStoring, audit: AdminAuditService, gate: AdminWriteGate) {
        self.store = store
        self.audit = audit
        self.gate = gate
    }

    // MARK: Reading

    /// The first `limit` documents by id order. Never loads a whole collection.
    public func listDocuments(collection: String, limit: Int) async throws -> [AdminDocument] {
        let documents = try await store.getDocuments(collection: collection, query: StoreQuery(limit: limit))
        return documents
            .map { AdminDocument(path: "\(collection)/\($0.id)", document: $0) }
            .sorted { $0.documentId.localizedStandardCompare($1.documentId) == .orderedAscending }
    }

    public func document(path: String) async throws -> AdminDocument? {
        try await store.getDocument(path: path).map { AdminDocument(path: path, document: $0) }
    }

    // MARK: Planning (read-only)

    public func plan(documentPath: String, edits: [AdminFieldEdit]) async throws -> AdminEditPlan {
        guard let current = try await document(path: documentPath) else { throw AdminError.notFound(documentPath) }
        var changes: [AdminFieldChange] = []
        for edit in edits {
            try Self.validate(field: edit.field)
            let before = current.fields[edit.field]
            if let before, !before.isEditable {
                throw AdminError.invalidValue("“\(edit.field)” holds a \(before.typeName) value that can't be edited here.")
            }
            if let value = edit.value, !value.isEditable {
                throw AdminError.invalidValue("That value can't be written from the console.")
            }
            guard before != edit.value else { continue }
            changes.append(AdminFieldChange(field: edit.field, before: before, after: edit.value))
        }
        guard !changes.isEmpty else { throw AdminError.nothingToChange }
        return Self.withBookkeeping(documentPath: documentPath, document: current, changes: changes)
    }

    // MARK: Writing

    /// Re-reads the document, refuses if a changed field moved since it was planned, records the audit event (with
    /// typed before/after snapshots) and only then writes.
    public func apply(_ plan: AdminEditPlan, reason: String, actor: AdminActor, action: String = "data.edit") async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        try await write(plan, reason: reason, actor: actor, action: action,
                        summary: "Edited \(plan.documentPath): \(plan.changes.map(\.field).joined(separator: ", "))")
    }

    /// Reverses an audited edit. Refuses if any field it touched has changed since.
    public func undo(eventId: String, reason: String, actor: AdminActor) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        guard let event = try await audit.document(id: eventId),
              let payload = event.data[Self.undoKey] as? [String: Any],
              let path = payload["path"] as? String,
              let beforeSnapshots = payload["before"] as? [[String: String]],
              let afterSnapshots = payload["after"] as? [[String: String]] else {
            throw AdminError.notUndoable("This event can't be undone.")
        }
        let before = try Self.decode(beforeSnapshots)
        let after = try Self.decode(afterSnapshots)
        guard let current = try await document(path: path) else { throw AdminError.notFound(path) }

        // Reverse: what the edit wrote is now expected, what it replaced is restored.
        let changes = after.keys.sorted().map { field in
            AdminFieldChange(field: field, before: after[field] ?? nil, after: before[field] ?? nil)
        }
        let plan = Self.withBookkeeping(documentPath: path, document: current, changes: changes)
        try await write(plan, reason: reason, actor: actor, action: "data.undo",
                        summary: "Undid edit of \(path): \(changes.map(\.field).joined(separator: ", "))")
    }

    // MARK: Private

    private func write(_ plan: AdminEditPlan, reason: String, actor: AdminActor, action: String, summary: String) async throws {
        guard let current = try await document(path: plan.documentPath) else { throw AdminError.notFound(plan.documentPath) }
        for change in plan.changes where current.fields[change.field] != change.before {
            throw AdminError.conflict("“\(change.field)”")
        }

        let fields = Self.storeFields(for: plan)

        try audit.record(
            action: action, summary: summary, target: plan.documentPath, reason: reason,
            before: Self.summary(plan.changes.map { ($0.field, $0.before) }),
            after: Self.summary(plan.changes.map { ($0.field, $0.after) }),
            actor: actor,
            extra: [Self.undoKey: [
                "path": plan.documentPath,
                "before": Self.encode(plan.changes.map { ($0.field, $0.before) }),
                "after": Self.encode(plan.changes.map { ($0.field, $0.after) })
            ]]
        )
        try await store.updateData(fields, path: plan.documentPath)
    }

    /// The `updateData` payload for a plan: its changes plus the sync bookkeeping.
    static func storeFields(for plan: AdminEditPlan) -> [String: Any] {
        var fields: [String: Any] = [:]
        for change in plan.changes + plan.bookkeeping {
            fields[change.field] = change.after.map { $0.storeValue ?? NSNull() } ?? StoreSentinel.deleteField
        }
        if plan.touchesServerTimestamp { fields["serverUpdatedAt"] = StoreSentinel.serverTimestamp }
        return fields
    }

    private static func validate(field: String) throws {
        let trimmed = field.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, trimmed == field, !field.contains("."), !field.contains("/"), field != "id" else {
            throw AdminError.invalidValue("Invalid field name “\(field)”.")
        }
    }

    /// Bumps `updatedAt` keeping its stored type (legacy docs store numbers; a Timestamp would break their delta
    /// queries, docs/decisions/sync.md) and flags the server timestamp for org documents.
    static func withBookkeeping(documentPath: String, document: AdminDocument, changes: [AdminFieldChange]) -> AdminEditPlan {
        let components = documentPath.split(separator: "/")
        let isOrgDocument = components.count == 4 && components[0] == "organizations"
        let editsUpdatedAt = changes.contains { $0.field == "updatedAt" }
        var bookkeeping: [AdminFieldChange] = []
        if !editsUpdatedAt, isOrgDocument || document.fields["updatedAt"] != nil {
            let existing = document.fields["updatedAt"]
            let now = Date()
            let value: AdminFieldValue
            switch existing {
            case .int, .double: value = .double(now.timeIntervalSince1970)
            default: value = .timestamp(now)
            }
            bookkeeping.append(AdminFieldChange(field: "updatedAt", before: existing, after: value))
        }
        return AdminEditPlan(documentPath: documentPath, document: document, changes: changes,
                             bookkeeping: bookkeeping, touchesServerTimestamp: isOrgDocument)
    }

    private static func summary(_ pairs: [(String, AdminFieldValue?)]) -> [String: String] {
        Dictionary(uniqueKeysWithValues: pairs.map { ($0.0, $0.1?.displayText ?? "(absent)") })
    }

    private static func encode(_ pairs: [(String, AdminFieldValue?)]) -> [[String: String]] {
        pairs.map { field, value in
            ["field": field, "type": value?.typeName ?? "absent", "text": value?.editableText ?? ""]
        }
    }

    /// `[field: nil]` means the field was absent.
    private static func decode(_ snapshots: [[String: String]]) throws -> [String: AdminFieldValue?] {
        var result: [String: AdminFieldValue?] = [:]
        for snapshot in snapshots {
            guard let field = snapshot["field"], let typeName = snapshot["type"], let text = snapshot["text"] else {
                throw AdminError.notUndoable("This event's snapshot is unreadable.")
            }
            if typeName == "absent" {
                result[field] = .some(nil)
            } else if let type = AdminFieldType(rawValue: typeName) {
                result[field] = .some(try AdminFieldValue.parse(text, as: type))
            } else {
                throw AdminError.notUndoable("“\(field)” held a \(typeName) value that can't be restored.")
            }
        }
        return result
    }
}
