import Testing
import Foundation
import ApoorvaModels
@testable import ApoorvaAdminCore

struct AdminServicesTests {
    private let admin = AdminActor(id: "admin-1", name: "Admin")

    private func makeServices(readOnly: Bool = false) -> (AdminServices, InMemoryStore, AdminWriteGate) {
        let store = InMemoryStore()
        let gate = AdminWriteGate(isReadOnly: readOnly)
        store.seed("organizations/org-b", ["name": "Bravo", "status": "Active"])
        store.seed("organizations/org-a", ["name": "alpha", "status": "weird"])
        store.seed("users/u1", ["email": "z@x.com", "name": "Zed", "role": "manager", "assignedOrgIds": ["org-a"]])
        store.seed("users/u2", ["email": "a@x.com", "role": "unknown_role", "assignedOrgIds": ["org-b"]])
        return (AdminServices(store: store, gate: gate), store, gate)
    }

    // MARK: Orgs

    @Test func listsOrgsSortedAndKeepsUnknownStatus() async throws {
        let (services, _, _) = makeServices()
        let orgs = try await services.orgs.listOrganizations()
        #expect(orgs.map(\.id) == ["org-a", "org-b"])
        #expect(orgs[0].status == nil)
        #expect(orgs[0].rawStatus == "weird")
        #expect(orgs[1].status == .active)
    }

    @Test func setStatusWritesAuditThenUpdates() async throws {
        let (services, store, _) = makeServices()
        try await services.orgs.setStatus(orgId: "org-b", to: .suspended, reason: "  unpaid  ", actor: admin)
        #expect(store.data(at: "organizations/org-b")?["status"] as? String == "Suspended")
        let audit = try #require(store.paths(in: "adminAuditEvents").first.flatMap { store.data(at: $0) })
        #expect(audit["action"] as? String == "org.status")
        #expect(audit["reason"] as? String == "unpaid")
        #expect(audit["before"] as? [String: String] == ["status": "Active"])
        #expect(audit["after"] as? [String: String] == ["status": "Suspended"])
        #expect(audit["actorId"] as? String == "admin-1")
    }

    @Test func setStatusNeedsReason() async {
        let (services, store, _) = makeServices()
        await #expect(throws: AdminError.reasonRequired) {
            try await services.orgs.setStatus(orgId: "org-b", to: .blocked, reason: "  ", actor: admin)
        }
        #expect(store.data(at: "organizations/org-b")?["status"] as? String == "Active")
    }

    @Test func setStatusOnMissingOrgThrows() async {
        let (services, _, _) = makeServices()
        await #expect(throws: AdminError.notFound("organizations/nope")) {
            try await services.orgs.setStatus(orgId: "nope", to: .active, reason: "x", actor: admin)
        }
    }

    @Test func readOnlyBlocksWritesAndAudit() async {
        let (services, store, gate) = makeServices(readOnly: true)
        await #expect(throws: AdminError.readOnly) {
            try await services.orgs.setStatus(orgId: "org-b", to: .blocked, reason: "x", actor: admin)
        }
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
        gate.setReadOnly(false)
        #expect((try? await services.orgs.setStatus(orgId: "org-b", to: .blocked, reason: "x", actor: admin)) != nil)
    }

    // MARK: Users

    @Test func listsUsersAndFiltersByOrg() async throws {
        let (services, _, _) = makeServices()
        let all = try await services.users.listUsers()
        #expect(all.map(\.id) == ["u2", "u1"])
        #expect(all[0].role == nil)
        #expect(all[1].role == .manager)
        let members = try await services.users.listUsers(orgId: "org-a")
        #expect(members.map(\.id) == ["u1"])
    }

    @Test func setRoleUpdatesAndAudits() async throws {
        let (services, store, _) = makeServices()
        try await services.users.setRole(userId: "u1", to: .admin, reason: "promoted", actor: admin)
        #expect(store.data(at: "users/u1")?["role"] as? String == "admin")
        let audit = try #require(store.paths(in: "adminAuditEvents").first.flatMap { store.data(at: $0) })
        #expect(audit["before"] as? [String: String] == ["role": "manager"])
        #expect(audit["after"] as? [String: String] == ["role": "admin"])
    }

    @Test func disableSetsSoftDeleteFlag() async throws {
        let (services, store, _) = makeServices()
        try await services.users.setDisabled(userId: "u1", true, reason: "left", actor: admin)
        #expect(store.data(at: "users/u1")?["isDeleted"] as? Bool == true)
        try await services.users.setDisabled(userId: "u1", false, reason: "back", actor: admin)
        #expect(store.data(at: "users/u1")?["isDeleted"] as? Bool == false)
    }

    @Test func adminCannotChangeOwnAccount() async {
        let (services, store, _) = makeServices()
        store.seed("users/admin-1", ["email": "me@x.com", "role": "super_admin"])
        await #expect(throws: AdminError.cannotModifySelf) {
            try await services.users.setRole(userId: "admin-1", to: .standard, reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.cannotModifySelf) {
            try await services.users.setDisabled(userId: "admin-1", true, reason: "x", actor: admin)
        }
    }

    // MARK: Audit

    @Test func recentEventsNewestFirst() async throws {
        let (services, store, _) = makeServices()
        store.seed("adminAuditEvents/old", ["summary": "old", "createdAt": Date(timeIntervalSince1970: 100)])
        store.seed("adminAuditEvents/new", ["summary": "new", "createdAt": Date(timeIntervalSince1970: 200)])
        let events = try await services.audit.recentEvents(limit: 1)
        #expect(events.map(\.summary) == ["new"])
    }

    // MARK: View models

    @MainActor @Test func organizationsViewModelFiltersAndChangesStatus() async {
        let (services, _, _) = makeServices()
        let model = OrganizationsViewModel(service: services.orgs, actor: admin)
        await model.load()
        #expect(model.organizations.count == 2)
        model.searchText = "brav"
        #expect(model.filtered.map(\.id) == ["org-b"])
        let ok = await model.setStatus(of: model.filtered[0], to: .suspended, reason: "test")
        #expect(ok)
        #expect(model.organizations.first { $0.id == "org-b" }?.status == .suspended)
        let failed = await model.setStatus(of: model.organizations[0], to: .active, reason: "")
        #expect(!failed)
        #expect(model.errorMessage == AdminError.reasonRequired.errorDescription)
    }
}
