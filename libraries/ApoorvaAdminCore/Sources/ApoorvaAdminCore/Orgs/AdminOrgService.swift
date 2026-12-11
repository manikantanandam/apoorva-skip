//
//  AdminOrgService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// Org lifecycle (docs/10): trial → active → suspended → blocked → deleted. Read case-insensitively because live
/// orgs store `Active`; written back capitalised to match.
public enum AdminOrgStatus: String, Sendable, CaseIterable, Identifiable {
    case trial, active, suspended, blocked, deleted

    public var id: String { rawValue }

    public init?(stored: String) {
        self.init(rawValue: stored.lowercased())
    }

    public var storedValue: String { rawValue.capitalized }
}

/// Lenient view of an `organizations/{id}` document: legacy docs with odd fields still list.
public struct AdminOrgSummary: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// The stored string, kept as-is so unknown values are visible.
    public let rawStatus: String
    public let createdAt: Date?
    public let isDeleted: Bool

    public var status: AdminOrgStatus? { AdminOrgStatus(stored: rawStatus) }

    init(document: StoreDocument) {
        id = document.id
        name = document.data["name"] as? String ?? document.id
        rawStatus = document.data["status"] as? String ?? ""
        createdAt = document.date("createdAt")
        isDeleted = document.data["isDeleted"] as? Bool ?? false
    }
}

public final class AdminOrgService: Sendable {
    private let store: FirestoreStoring
    private let audit: AdminAuditService
    private let gate: AdminWriteGate

    public init(store: FirestoreStoring, audit: AdminAuditService, gate: AdminWriteGate) {
        self.store = store
        self.audit = audit
        self.gate = gate
    }

    public func listOrganizations() async throws -> [AdminOrgSummary] {
        let documents = try await store.getDocuments(collection: "organizations", query: .all)
        return documents.map(AdminOrgSummary.init(document:))
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public func setStatus(orgId: String, to status: AdminOrgStatus, reason: String, actor: AdminActor) async throws {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        let path = "organizations/\(orgId)"
        guard let document = try await store.getDocument(path: path) else { throw AdminError.notFound(path) }
        let before = document.data["status"] as? String ?? ""

        try audit.record(action: "org.status",
                         summary: "Set \(document.data["name"] as? String ?? orgId) to \(status.storedValue)",
                         target: path, reason: reason,
                         before: ["status": before], after: ["status": status.storedValue], actor: actor)
        try await store.updateData([
            "status": status.storedValue,
            "updatedAt": Date(),
            "serverUpdatedAt": StoreSentinel.serverTimestamp
        ], path: path)
    }
}
