//
//  AdminAuditService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// One admin write. Lives in the top-level `adminAuditEvents` collection (append-only in the rules draft).
public struct AdminAuditEvent: Identifiable, Sendable, Equatable {
    public let id: String
    public let action: String
    public let summary: String
    public let actorId: String
    public let actorName: String
    /// Firestore path of the document that changed.
    public let target: String
    public let reason: String
    public let before: [String: String]
    public let after: [String: String]
    public let createdAt: Date?
    /// True when the event holds a typed snapshot of what it replaced (data edits), so it can be undone.
    public let isUndoable: Bool
}

public final class AdminAuditService: Sendable {
    public static let collection = "adminAuditEvents"

    private let store: FirestoreStoring

    public init(store: FirestoreStoring) {
        self.store = store
    }

    /// Queued write; callers record the event first and only then change the data, so a failed audit blocks the change.
    public func record(action: String,
                       summary: String,
                       target: String,
                       reason: String,
                       before: [String: String],
                       after: [String: String],
                       actor: AdminActor,
                       extra: [String: Any] = [:]) throws {
        let id = UUID().uuidString
        let base: [String: Any] = [
            "id": id,
            "action": action,
            "summary": summary,
            "actorId": actor.id,
            "actorName": actor.name,
            "target": target,
            "reason": reason,
            "before": before,
            "after": after,
            "createdAt": Date(),
            "serverCreatedAt": StoreSentinel.serverTimestamp
        ]
        try store.setData(base.merging(extra) { current, _ in current }, path: "\(Self.collection)/\(id)", merge: false)
    }

    /// The raw audit document, for undo.
    func document(id: String) async throws -> StoreDocument? {
        try await store.getDocument(path: "\(Self.collection)/\(id)")
    }

    /// Newest first. Reads the whole collection (the store has no ordering/limit yet), so it is capped client-side.
    public func recentEvents(limit: Int = 200) async throws -> [AdminAuditEvent] {
        let documents = try await store.getDocuments(collection: Self.collection, query: .all)
        let events = documents.map(Self.event(from:))
        let sorted = events.sorted { ($0.createdAt ?? .distantPast) > ($1.createdAt ?? .distantPast) }
        return Array(sorted.prefix(limit))
    }

    private static func event(from document: StoreDocument) -> AdminAuditEvent {
        let data = document.data
        return AdminAuditEvent(
            id: document.id,
            action: data["action"] as? String ?? "",
            summary: data["summary"] as? String ?? "",
            actorId: data["actorId"] as? String ?? "",
            actorName: data["actorName"] as? String ?? "",
            target: data["target"] as? String ?? "",
            reason: data["reason"] as? String ?? "",
            before: data["before"] as? [String: String] ?? [:],
            after: data["after"] as? [String: String] ?? [:],
            createdAt: document.date("createdAt"),
            isUndoable: data[AdminDataService.undoKey] != nil
        )
    }
}
