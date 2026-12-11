//
//  AdminMembershipService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaModels
import ApoorvaServices

/// A user in an org, with the role they hold there.
public struct AdminMemberRow: Identifiable, Sendable, Equatable {
    public var id: String { user.id }
    public let user: AdminUserSummary
    /// `orgMembership.{orgId}.role`, or the role derived from the legacy `users.role` when there's no entry.
    public let orgRole: String
}

/// An org a user belongs to. `org` is nil when the id no longer resolves to an organization document.
public struct AdminUserOrgRow: Identifiable, Sendable, Equatable {
    public var id: String { orgId }
    public let orgId: String
    public let org: AdminOrgSummary?
    public let orgRole: String
}

/// Assigns users to organizations and back. Membership lives on `users/{uid}` (docs/12): `assignedOrgIds`,
/// `assignedOrgs` and `orgMembership.{orgId}` are kept in step, as `MemberInviteService` does. The legacy
/// `users.role` is never rewritten.
public final class AdminMembershipService: Sendable {
    private let store: FirestoreStoring
    private let audit: AdminAuditService
    private let gate: AdminWriteGate

    public init(store: FirestoreStoring, audit: AdminAuditService, gate: AdminWriteGate) {
        self.store = store
        self.audit = audit
        self.gate = gate
    }

    public func members(of orgId: String) async throws -> [AdminMemberRow] {
        let query = StoreQuery(conditions: [.arrayContains(field: "assignedOrgIds", value: orgId)])
        let documents = try await store.getDocuments(collection: "users", query: query)
        return documents
            .map { AdminMemberRow(user: AdminUserSummary(document: $0), orgRole: Self.orgRole(in: $0, orgId: orgId)) }
            .sorted { $0.user.email.localizedCaseInsensitiveCompare($1.user.email) == .orderedAscending }
    }

    public func orgs(of userId: String) async throws -> [AdminUserOrgRow] {
        let path = "users/\(userId)"
        guard let document = try await store.getDocument(path: path) else { throw AdminError.notFound(path) }
        var rows: [AdminUserOrgRow] = []
        for orgId in AdminUserSummary(document: document).assignedOrgIds {
            let org = try await store.getDocument(path: "organizations/\(orgId)").map(AdminOrgSummary.init(document:))
            rows.append(AdminUserOrgRow(orgId: orgId, org: org, orgRole: Self.orgRole(in: document, orgId: orgId)))
        }
        return rows.sorted { ($0.org?.name ?? $0.orgId).localizedCaseInsensitiveCompare($1.org?.name ?? $1.orgId) == .orderedAscending }
    }

    public func add(userId: String, toOrg orgId: String, role: OrgRole, reason: String, actor: AdminActor) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        let userPath = "users/\(userId)"
        guard let user = try await store.getDocument(path: userPath) else { throw AdminError.notFound(userPath) }
        let orgPath = "organizations/\(orgId)"
        guard let org = try await store.getDocument(path: orgPath) else { throw AdminError.notFound(orgPath) }
        let summary = AdminUserSummary(document: user)
        guard !summary.assignedOrgIds.contains(orgId) else {
            throw AdminError.invalidValue("\(summary.email) is already a member of this organization.")
        }
        let orgName = org.data["name"] as? String ?? orgId
        let now = Date()

        try audit.record(action: "membership.add", summary: "Added \(summary.email) to \(orgName) as \(role.rawValue)",
                         target: userPath, reason: reason,
                         before: ["orgId": "", "role": ""], after: ["orgId": orgId, "role": role.rawValue],
                         actor: actor)
        var assigned = Self.snapshots(in: user).filter { ($0["orgId"] as? String) != orgId }
        assigned.append(["orgId": orgId, "name": orgName, "accentColor": "#FF5733"])
        try await store.updateData([
            "assignedOrgIds": StoreArrayUnion([orgId]),
            "assignedOrgs": assigned,
            "orgMembership.\(orgId)": ["role": role.rawValue, "isActive": true, "joinedAt": now],
            "updatedAt": now,
            "updatedTimestamp": now.timeIntervalSince1970
        ], path: userPath)
    }

    public func remove(userId: String, fromOrg orgId: String, reason: String, actor: AdminActor) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        guard userId != actor.id else { throw AdminError.cannotModifySelf }
        let userPath = "users/\(userId)"
        guard let user = try await store.getDocument(path: userPath) else { throw AdminError.notFound(userPath) }
        let summary = AdminUserSummary(document: user)
        guard summary.assignedOrgIds.contains(orgId) else { throw AdminError.nothingToChange }
        let orgName = try await store.getDocument(path: "organizations/\(orgId)")?.data["name"] as? String ?? orgId
        let previousRole = Self.orgRole(in: user, orgId: orgId)
        let now = Date()

        try audit.record(action: "membership.remove", summary: "Removed \(summary.email) from \(orgName)",
                         target: userPath, reason: reason,
                         before: ["orgId": orgId, "role": previousRole], after: ["orgId": "", "role": ""],
                         actor: actor)
        var fields: [String: Any] = [
            "assignedOrgIds": StoreArrayRemove([orgId]),
            "assignedOrgs": Self.snapshots(in: user).filter { ($0["orgId"] as? String) != orgId },
            "orgMembership.\(orgId)": StoreSentinel.deleteField,
            "updatedAt": now,
            "updatedTimestamp": now.timeIntervalSince1970
        ]
        // Don't leave a removed org as the user's current one.
        if let selected = user.data["selectedOrganization"] as? [String: Any], selected["orgId"] as? String == orgId {
            fields["selectedOrganization"] = StoreSentinel.deleteField
        }
        try await store.updateData(fields, path: userPath)
    }

    /// Changes the user's role in one org (`orgMembership.{orgId}.role`); the legacy `users.role` is untouched.
    public func setRole(userId: String, inOrg orgId: String, to role: OrgRole, reason: String,
                        actor: AdminActor) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        guard userId != actor.id else { throw AdminError.cannotModifySelf }
        let userPath = "users/\(userId)"
        guard let user = try await store.getDocument(path: userPath) else { throw AdminError.notFound(userPath) }
        let summary = AdminUserSummary(document: user)
        guard summary.assignedOrgIds.contains(orgId) else { throw AdminError.notFound("\(userPath) in \(orgId)") }
        let previous = Self.orgRole(in: user, orgId: orgId)
        guard previous != role.rawValue else { throw AdminError.nothingToChange }
        let now = Date()

        try audit.record(action: "membership.role", summary: "Set \(summary.email) to \(role.rawValue) in \(orgId)",
                         target: userPath, reason: reason,
                         before: ["orgId": orgId, "role": previous], after: ["orgId": orgId, "role": role.rawValue],
                         actor: actor)
        try await store.updateData([
            "orgMembership.\(orgId).role": role.rawValue,
            "updatedAt": now,
            "updatedTimestamp": now.timeIntervalSince1970
        ], path: userPath)
    }

    private static func snapshots(in document: StoreDocument) -> [[String: Any]] {
        document.data["assignedOrgs"] as? [[String: Any]] ?? []
    }

    private static func orgRole(in document: StoreDocument, orgId: String) -> String {
        let entry = (document.data["orgMembership"] as? [String: Any])?[orgId] as? [String: Any]
        if let role = entry?["role"] as? String { return role }
        return (document.data["role"] as? String).flatMap(AppUserRole.init(rawValue:)).map { OrgRole(appRole: $0).rawValue } ?? ""
    }
}
