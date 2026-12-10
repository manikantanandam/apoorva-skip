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
    public let audit: AdminAuditService
    public let data: AdminDataService

    public init(store: FirestoreStoring, gate: AdminWriteGate) {
        let audit = AdminAuditService(store: store)
        self.audit = audit
        self.data = AdminDataService(store: store, audit: audit, gate: gate)
        self.orgs = AdminOrgService(store: store, audit: audit, gate: gate)
        self.users = AdminUserService(store: store, audit: audit, gate: gate)
    }
}
