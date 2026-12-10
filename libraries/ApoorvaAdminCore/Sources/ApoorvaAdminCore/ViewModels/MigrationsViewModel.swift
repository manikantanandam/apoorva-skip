//
//  MigrationsViewModel.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation

public enum AdminMigrationKind: String, CaseIterable, Identifiable, Sendable {
    case backfillField = "Add a missing field"
    case legacyDate = "Convert text dates to Timestamp"

    public var id: String { rawValue }
}

public enum AdminScopeKind: String, CaseIterable, Identifiable, Sendable {
    case topLevel = "Top-level collection"
    case allOrgs = "All organizations"
    case oneOrg = "One organization"

    public var id: String { rawValue }
}

/// Drives the Migrations screen: choose → scan (dry run) → review → apply → (later) roll back.
@MainActor
@Observable
public final class MigrationsViewModel {
    public enum Phase: Equatable {
        case idle
        case scanning(scanned: Int)
        case ready(AdminMigrationReport)
        case applying(AdminMigrationProgress)
        case finished(AdminMigrationRun)
    }

    // What to run
    public var kind: AdminMigrationKind = .legacyDate
    public var field = ""
    public var valueType: AdminFieldType = .bool
    public var valueText = "false"
    // Where
    public var scopeKind: AdminScopeKind = .topLevel
    public var orgId = ""
    public var collection = "users"
    public var maxDocuments = 5000

    public private(set) var phase: Phase = .idle
    public private(set) var orgs: [AdminOrgSummary] = []
    public private(set) var backups: [AdminBackupSummary] = []
    public private(set) var errorMessage: String?

    @ObservationIgnored private let service: AdminMigrationService
    @ObservationIgnored private let orgService: AdminOrgService
    @ObservationIgnored private let actor: AdminActor
    @ObservationIgnored private var task: Task<Void, Never>?

    public init(service: AdminMigrationService, orgService: AdminOrgService, actor: AdminActor) {
        self.service = service
        self.orgService = orgService
        self.actor = actor
    }

    public var collections: [String] {
        scopeKind == .topLevel ? AdminDataService.topLevelCollections : AdminDataService.orgCollections
    }

    public var isBusy: Bool {
        switch phase {
        case .scanning, .applying: true
        default: false
        }
    }

    public func load() async {
        backups = service.backups.list()
        do {
            orgs = try await orgService.listOrganizations()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public func scopeChanged() {
        collection = collections.contains(collection) ? collection : (collections.first ?? "")
        phase = .idle
    }

    public func makeMigration() throws -> AdminMigration {
        let name = field.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { throw AdminError.invalidValue("Enter a field name.") }
        switch kind {
        case .legacyDate:
            return LegacyDateMigration(field: name)
        case .backfillField:
            return BackfillFieldMigration(field: name, value: try AdminFieldValue.parse(valueText, as: valueType))
        }
    }

    public func makeScope() throws -> AdminMigrationScope {
        switch scopeKind {
        case .topLevel: return .topLevel(collection)
        case .allOrgs: return .allOrgs(collection)
        case .oneOrg:
            guard !orgId.isEmpty else { throw AdminError.invalidValue("Choose an organization.") }
            return .org(id: orgId, collection: collection)
        }
    }

    /// Dry run: reads, writes nothing.
    public func scan() {
        guard !isBusy else { return }
        errorMessage = nil
        let migration: AdminMigration
        let scope: AdminMigrationScope
        do {
            migration = try makeMigration()
            scope = try makeScope()
        } catch {
            errorMessage = error.localizedDescription
            return
        }
        phase = .scanning(scanned: 0)
        let limit = maxDocuments
        task = Task { [service] in
            do {
                let report = try await service.scan(migration, scope: scope, maxDocuments: limit) { count in
                    Task { @MainActor [weak self] in self?.scanProgress(count) }
                }
                phase = .ready(report)
            } catch is CancellationError {
                phase = .idle
            } catch {
                errorMessage = error.localizedDescription
                phase = .idle
            }
        }
    }

    public func apply(reason: String) {
        guard case .ready(let report) = phase else { return }
        errorMessage = nil
        phase = .applying(AdminMigrationProgress(done: 0, total: report.items.count))
        task = Task { [service, actor] in
            do {
                let run = try await service.apply(report, reason: reason, actor: actor) { progress in
                    Task { @MainActor [weak self] in self?.applyProgress(progress) }
                }
                phase = .finished(run)
            } catch {
                errorMessage = error.localizedDescription
                phase = .ready(report)
            }
            backups = service.backups.list()
        }
    }

    /// Stops a scan, or an apply after the current document.
    public func cancel() {
        task?.cancel()
    }

    public func reset() {
        phase = .idle
        errorMessage = nil
    }

    public func rollback(_ backup: AdminBackupSummary, reason: String) {
        guard !isBusy else { return }
        errorMessage = nil
        phase = .applying(AdminMigrationProgress(done: 0, total: backup.documentCount))
        task = Task { [service, actor] in
            do {
                let run = try await service.rollback(runId: backup.id, reason: reason, actor: actor) { progress in
                    Task { @MainActor [weak self] in self?.applyProgress(progress) }
                }
                phase = .finished(run)
            } catch {
                errorMessage = error.localizedDescription
                phase = .idle
            }
            backups = service.backups.list()
        }
    }

    private func scanProgress(_ count: Int) {
        if case .scanning = phase { phase = .scanning(scanned: count) }
    }

    private func applyProgress(_ progress: AdminMigrationProgress) {
        if case .applying = phase { phase = .applying(progress) }
    }
}
