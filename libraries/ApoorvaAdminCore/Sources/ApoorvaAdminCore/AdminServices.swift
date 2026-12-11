//
//  AdminServices.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

/// The console's backend services, all sharing one store, audit trail and write gate.
public struct AdminServices: Sendable {
    public let orgs: AdminOrgService
    public let users: AdminUserService
    public let memberships: AdminMembershipService
    public let audit: AdminAuditService
    public let data: AdminDataService
    public let migrations: AdminMigrationService
    public let reports: AdminReportsService

    /// - Parameter backupDirectory: where migration backups are kept (per environment in the app); a throwaway
    ///   temporary folder when nil.
    public init(store: FirestoreStoring, gate: AdminWriteGate, backupDirectory: URL? = nil) {
        let audit = AdminAuditService(store: store)
        self.audit = audit
        self.data = AdminDataService(store: store, audit: audit, gate: gate)
        self.orgs = AdminOrgService(store: store, audit: audit, gate: gate)
        self.users = AdminUserService(store: store, audit: audit, gate: gate)
        self.memberships = AdminMembershipService(store: store, audit: audit, gate: gate)
        self.reports = AdminReportsService(store: store)
        let directory = backupDirectory
            ?? FileManager.default.temporaryDirectory.appending(path: "apoorva-admin-backups-\(UUID().uuidString)")
        self.migrations = AdminMigrationService(store: store, audit: audit, gate: gate,
                                                backups: AdminBackupStore(directory: directory))
    }
}
