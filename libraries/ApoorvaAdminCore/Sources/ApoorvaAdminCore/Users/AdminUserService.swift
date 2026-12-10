//
//  AdminUserService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaModels
import ApoorvaServices

/// Lenient view of a `users/{uid}` document.
public struct AdminUserSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    public let email: String
    /// The stored string, kept as-is so unknown roles are visible.
    public let rawRole: String
    public let assignedOrgIds: [String]
    /// Soft-deleted users can't sign in to the apps (`isDeleted`).
    public let isDisabled: Bool

    public var role: AppUserRole? { AppUserRole(rawValue: rawRole) }

    init(document: StoreDocument) {
        id = document.id
        name = document.data["name"] as? String ?? ""
        email = document.data["email"] as? String ?? ""
        rawRole = document.data["role"] as? String ?? ""
        assignedOrgIds = document.data["assignedOrgIds"] as? [String] ?? []
        isDisabled = document.data["isDeleted"] as? Bool ?? false
    }
}

public final class AdminUserService: Sendable {
    private let store: FirestoreStoring
    private let audit: AdminAuditService
    private let gate: AdminWriteGate

    public init(store: FirestoreStoring, audit: AdminAuditService, gate: AdminWriteGate) {
        self.store = store
        self.audit = audit
        self.gate = gate
    }

    /// All users, or the members of one org.
    public func listUsers(orgId: String? = nil) async throws -> [AdminUserSummary] {
        let query = orgId.map { StoreQuery(conditions: [.arrayContains(field: "assignedOrgIds", value: $0)]) } ?? .all
        let documents = try await store.getDocuments(collection: "users", query: query)
        return documents.map(AdminUserSummary.init(document:))
            .sorted { $0.email.localizedCaseInsensitiveCompare($1.email) == .orderedAscending }
    }

    public func setRole(userId: String, to role: AppUserRole, reason: String, actor: AdminActor) async throws {
        try await change(userId: userId, reason: reason, actor: actor, action: "user.role",
                         field: "role", newValue: role.rawValue, summary: { "Set \($0) to \(role.rawValue)" })
    }

    /// Disables (soft-deletes) or re-enables a user.
    public func setDisabled(userId: String, _ disabled: Bool, reason: String, actor: AdminActor) async throws {
        try await change(userId: userId, reason: reason, actor: actor, action: "user.disabled",
                         field: "isDeleted", newValue: disabled,
                         summary: { "\(disabled ? "Disabled" : "Re-enabled") \($0)" })
    }

    private func change(userId: String, reason: String, actor: AdminActor, action: String,
                        field: String, newValue: Any, summary: (String) -> String) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        guard userId != actor.id else { throw AdminError.cannotModifySelf }
        let path = "users/\(userId)"
        guard let document = try await store.getDocument(path: path) else { throw AdminError.notFound(path) }
        let label = document.data["email"] as? String ?? userId

        try audit.record(action: action, summary: summary(label), target: path, reason: reason,
                         before: [field: Self.text(document.data[field])], after: [field: Self.text(newValue)],
                         actor: actor)
        try await store.updateData([
            field: newValue,
            "updatedAt": Date(),
            "updatedTimestamp": Date().timeIntervalSince1970
        ], path: path)
    }

    private static func text(_ value: Any?) -> String {
        value.map { "\($0)" } ?? ""
    }
}
