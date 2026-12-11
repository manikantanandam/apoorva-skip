//
//  AdminMigrationService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// Scan (dry run) → apply (backup, audit, throttled writes, finish event) → rollback. Writes go document by
/// document through `FirestoreStoring`, each re-checked against what the scan saw.
public final class AdminMigrationService: Sendable {
    public static let pageSize = 300
    /// Pause after this many documents so a big run doesn't hammer Firestore.
    static let throttleEvery = 25

    private let store: FirestoreStoring
    private let audit: AdminAuditService
    private let gate: AdminWriteGate
    public let backups: AdminBackupStore
    private let pause: Duration

    public init(store: FirestoreStoring, audit: AdminAuditService, gate: AdminWriteGate, backups: AdminBackupStore,
                pause: Duration = .milliseconds(50)) {
        self.store = store
        self.audit = audit
        self.gate = gate
        self.backups = backups
        self.pause = pause
    }

    // MARK: Scan

    /// Reads documents page by page and collects what `migration` would change. Writes nothing and reads at most
    /// `maxDocuments` (a cost guard); `progress` reports documents scanned so far.
    public func scan(_ migration: AdminMigration,
                     scope: AdminMigrationScope,
                     maxDocuments: Int = 5000,
                     progress: @Sendable (Int) -> Void = { _ in }) async throws -> AdminMigrationReport {
        var scanned = 0
        var items: [AdminMigrationItem] = []
        var isCapped = false

        collections: for collection in try await collectionPaths(for: scope) {
            var cursor: String?
            while true {
                try Task.checkCancellation()
                let page = try await store.getDocuments(
                    collection: collection,
                    query: StoreQuery(limit: Self.pageSize, startAfterDocumentId: cursor)
                )
                for document in page {
                    if scanned >= maxDocuments {
                        isCapped = true
                        break collections
                    }
                    scanned += 1
                    let adminDocument = AdminDocument(path: "\(collection)/\(document.id)", document: document)
                    let changes = Self.changes(migration.edits(for: adminDocument), in: adminDocument)
                    if !changes.isEmpty { items.append(AdminMigrationItem(path: adminDocument.path, changes: changes)) }
                }
                progress(scanned)
                guard page.count == Self.pageSize, let last = page.last else { break }
                cursor = last.id
            }
        }
        return AdminMigrationReport(migrationId: migration.id, title: migration.title, scope: scope,
                                    scanned: scanned, items: items, isCapped: isCapped)
    }

    // MARK: Apply

    /// Backs up what will change, audits the run, then writes. Documents that changed since the scan are skipped.
    /// Cancelling the calling task stops after the current document; run the scan again to resume.
    public func apply(_ report: AdminMigrationReport,
                      reason: String,
                      actor: AdminActor,
                      progress: @Sendable (AdminMigrationProgress) -> Void = { _ in }) async throws -> AdminMigrationRun {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        guard !report.items.isEmpty else { throw AdminError.nothingToChange }

        let runId = UUID().uuidString
        try backups.save(AdminMigrationBackup(
            runId: runId, migrationId: report.migrationId, title: report.title, scope: report.scope.description,
            createdAt: Date(), actorName: actor.name, reason: reason,
            items: report.items.map { item in
                AdminBackupItem(path: item.path, changes: item.changes.map {
                    AdminBackupChange(field: $0.field, before: $0.before.map(AdminValueSnapshot.init),
                                      after: $0.after.map(AdminValueSnapshot.init))
                })
            }))
        try audit.record(action: "migration.apply",
                         summary: "Started “\(report.title)” on \(report.items.count) documents",
                         target: report.scope.description, reason: reason, before: [:],
                         after: ["run": runId, "documents": String(report.items.count)], actor: actor)

        var applied = 0, skipped = 0, failed = 0
        var cancelled = false
        for (index, item) in report.items.enumerated() {
            // Read-only can be switched on mid-run; stop and keep what's done (the backup still covers it).
            if Task.isCancelled || !isWritable {
                cancelled = true
                break
            }
            switch await write(item.changes, to: item.path) {
            case .applied: applied += 1
            case .skipped: skipped += 1
            case .failed: failed += 1
            }
            progress(AdminMigrationProgress(done: index + 1, total: report.items.count))
            if (index + 1) % Self.throttleEvery == 0 { try? await Task.sleep(for: pause) }
        }

        try audit.record(action: "migration.finish",
                         summary: "“\(report.title)”: \(applied) applied, \(skipped) skipped, \(failed) failed"
                            + (cancelled ? " (cancelled)" : ""),
                         target: report.scope.description, reason: reason, before: [:],
                         after: ["run": runId, "applied": String(applied), "skipped": String(skipped),
                                 "failed": String(failed)], actor: actor)
        return AdminMigrationRun(id: runId, title: report.title, applied: applied, skipped: skipped,
                                 failed: failed, wasCancelled: cancelled)
    }

    // MARK: Rollback

    /// Puts back what a run replaced. A document is only restored if it still holds what the run wrote.
    public func rollback(runId: String,
                         reason: String,
                         actor: AdminActor,
                         progress: @Sendable (AdminMigrationProgress) -> Void = { _ in }) async throws -> AdminMigrationRun {
        try gate.checkWritable()
        let reason = try requireReason(reason)
        let backup = try backups.load(runId: runId)

        try audit.record(action: "migration.rollback",
                         summary: "Rolling back “\(backup.title)” (\(backup.items.count) documents)",
                         target: backup.scope, reason: reason, before: [:], after: ["run": runId], actor: actor)

        var restored = 0, skipped = 0, failed = 0
        var stopped = false
        for (index, item) in backup.items.enumerated() {
            if !isWritable {
                stopped = true
                break
            }
            do {
                // The run changed `before` into `after`; undoing it expects `after` and writes `before`.
                let reversed = try item.changes.map {
                    AdminFieldChange(field: $0.field, before: try $0.after?.value(), after: try $0.before?.value())
                }
                switch await write(reversed, to: item.path) {
                case .applied: restored += 1
                case .skipped: skipped += 1
                case .failed: failed += 1
                }
            } catch {
                failed += 1
            }
            progress(AdminMigrationProgress(done: index + 1, total: backup.items.count))
            if (index + 1) % Self.throttleEvery == 0 { try? await Task.sleep(for: pause) }
        }
        // A stopped rollback stays available to run again.
        if !stopped { try backups.markRolledBack(runId: runId) }
        try audit.record(action: "migration.rollback.finish",
                         summary: "Rolled back “\(backup.title)”: \(restored) restored, \(skipped) skipped, \(failed) failed"
                            + (stopped ? " (stopped: read-only)" : ""),
                         target: backup.scope, reason: reason, before: [:],
                         after: ["run": runId, "restored": String(restored), "skipped": String(skipped),
                                 "failed": String(failed)], actor: actor)
        return AdminMigrationRun(id: runId, title: backup.title, applied: restored, skipped: skipped,
                                 failed: failed, wasCancelled: stopped)
    }

    // MARK: Private

    private var isWritable: Bool { (try? gate.checkWritable()) != nil }

    private enum WriteOutcome { case applied, skipped, failed }

    /// Writes `changes` only if the document still matches their `before` values.
    private func write(_ changes: [AdminFieldChange], to path: String) async -> WriteOutcome {
        do {
            guard let document = try await store.getDocument(path: path) else { return .skipped }
            let current = AdminDocument(path: path, document: document)
            guard changes.allSatisfy({ current.fields[$0.field] == $0.before }) else { return .skipped }
            let plan = AdminDataService.withBookkeeping(documentPath: path, document: current, changes: changes)
            try await store.updateData(AdminDataService.storeFields(for: plan), path: path)
            return .applied
        } catch {
            return .failed
        }
    }

    private func collectionPaths(for scope: AdminMigrationScope) async throws -> [String] {
        switch scope {
        case .topLevel(let name):
            return [name]
        case .org(let id, let name):
            return ["organizations/\(id)/\(name)"]
        case .allOrgs(let name):
            let orgs = try await store.getDocuments(collection: "organizations", query: .all)
            return orgs.map { "organizations/\($0.id)/\(name)" }.sorted()
        }
    }

    private static func changes(_ edits: [AdminFieldEdit], in document: AdminDocument) -> [AdminFieldChange] {
        edits.compactMap { edit in
            let before = document.fields[edit.field]
            guard before != edit.value, before?.isEditable ?? true, edit.value?.isEditable ?? true else { return nil }
            return AdminFieldChange(field: edit.field, before: before, after: edit.value)
        }
    }
}
