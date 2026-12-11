import Testing
import Foundation
import ApoorvaModels
@testable import ApoorvaAdminCore

struct AdminMembershipTests {
    private let admin = AdminActor(id: "admin-1", name: "Admin")

    private func makeServices(readOnly: Bool = false) -> (AdminServices, InMemoryStore, AdminWriteGate) {
        let store = InMemoryStore()
        let gate = AdminWriteGate(isReadOnly: readOnly)
        store.seed("organizations/org-a", ["name": "Alpha", "status": "Active"])
        store.seed("organizations/org-b", ["name": "Bravo", "status": "Active"])
        store.seed("users/u1", [
            "email": "z@x.com", "role": "manager", "assignedOrgIds": ["org-a"],
            "assignedOrgs": [["orgId": "org-a", "name": "Alpha", "accentColor": "#000000"]],
            "orgMembership": ["org-a": ["role": "cashier"]],
            "selectedOrganization": ["orgId": "org-a", "name": "Alpha", "accentColor": "#000000"]
        ])
        store.seed("users/u2", ["email": "a@x.com", "role": "standard", "assignedOrgIds": []])
        return (AdminServices(store: store, gate: gate), store, gate)
    }

    @Test func listsMembersAndOrgsWithRoles() async throws {
        let (services, _, _) = makeServices()
        let members = try await services.memberships.members(of: "org-a")
        #expect(members.map(\.id) == ["u1"])
        #expect(members[0].orgRole == "cashier")
        let orgs = try await services.memberships.orgs(of: "u1")
        #expect(orgs.map(\.orgId) == ["org-a"])
        #expect(orgs[0].org?.name == "Alpha")
    }

    @Test func addUpdatesAllThreeFieldsAndAudits() async throws {
        let (services, store, _) = makeServices()
        try await services.memberships.add(userId: "u2", toOrg: "org-b", role: .manager, reason: " onboarding ", actor: admin)
        let user = try #require(store.data(at: "users/u2"))
        #expect(user["assignedOrgIds"] as? [String] == ["org-b"])
        #expect((user["assignedOrgs"] as? [[String: Any]])?.first?["orgId"] as? String == "org-b")
        #expect(((user["orgMembership"] as? [String: Any])?["org-b"] as? [String: Any])?["role"] as? String == "manager")
        #expect(user["role"] as? String == "standard")
        let audit = try #require(store.paths(in: "adminAuditEvents").first.flatMap { store.data(at: $0) })
        #expect(audit["action"] as? String == "membership.add")
        #expect(audit["reason"] as? String == "onboarding")
        #expect(audit["target"] as? String == "users/u2")
    }

    @Test func addRejectsExistingMemberAndMissingDocs() async {
        let (services, store, _) = makeServices()
        await #expect(throws: AdminError.self) {
            try await services.memberships.add(userId: "u1", toOrg: "org-a", role: .cashier, reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.notFound("organizations/nope")) {
            try await services.memberships.add(userId: "u2", toOrg: "nope", role: .cashier, reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.notFound("users/nope")) {
            try await services.memberships.add(userId: "nope", toOrg: "org-a", role: .cashier, reason: "x", actor: admin)
        }
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
    }

    @Test func removeClearsAllThreeFieldsAndSelectedOrg() async throws {
        let (services, store, _) = makeServices()
        try await services.memberships.remove(userId: "u1", fromOrg: "org-a", reason: "left", actor: admin)
        let user = try #require(store.data(at: "users/u1"))
        #expect((user["assignedOrgIds"] as? [String])?.isEmpty == true)
        #expect((user["assignedOrgs"] as? [[String: Any]])?.isEmpty == true)
        #expect((user["orgMembership"] as? [String: Any])?["org-a"] == nil)
        #expect(user["selectedOrganization"] == nil)
        let audit = try #require(store.paths(in: "adminAuditEvents").first.flatMap { store.data(at: $0) })
        #expect(audit["action"] as? String == "membership.remove")
        #expect(audit["before"] as? [String: String] == ["orgId": "org-a", "role": "cashier"])
    }

    @Test func setRoleUpdatesOrgMembershipOnlyAndAudits() async throws {
        let (services, store, _) = makeServices()
        try await services.memberships.setRole(userId: "u1", inOrg: "org-a", to: .manager, reason: "promoted", actor: admin)
        let user = try #require(store.data(at: "users/u1"))
        #expect(((user["orgMembership"] as? [String: Any])?["org-a"] as? [String: Any])?["role"] as? String == "manager")
        #expect(user["role"] as? String == "manager")
        let audit = try #require(store.paths(in: "adminAuditEvents").first.flatMap { store.data(at: $0) })
        #expect(audit["action"] as? String == "membership.role")
        #expect(audit["before"] as? [String: String] == ["orgId": "org-a", "role": "cashier"])
        await #expect(throws: AdminError.nothingToChange) {
            try await services.memberships.setRole(userId: "u1", inOrg: "org-a", to: .manager, reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.cannotModifySelf) {
            try await services.memberships.setRole(userId: "u1", inOrg: "org-a", to: .owner, reason: "x",
                                                   actor: AdminActor(id: "u1", name: "Self"))
        }
    }

    @Test func removeGuards() async {
        let (services, store, _) = makeServices()
        await #expect(throws: AdminError.nothingToChange) {
            try await services.memberships.remove(userId: "u2", fromOrg: "org-a", reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.cannotModifySelf) {
            try await services.memberships.remove(userId: "u1", fromOrg: "org-a", reason: "x",
                                                  actor: AdminActor(id: "u1", name: "Self"))
        }
        await #expect(throws: AdminError.reasonRequired) {
            try await services.memberships.remove(userId: "u1", fromOrg: "org-a", reason: " ", actor: admin)
        }
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
    }

    @Test func readOnlyBlocksMembershipChanges() async {
        let (services, store, _) = makeServices(readOnly: true)
        await #expect(throws: AdminError.readOnly) {
            try await services.memberships.add(userId: "u2", toOrg: "org-b", role: .cashier, reason: "x", actor: admin)
        }
        await #expect(throws: AdminError.readOnly) {
            try await services.memberships.remove(userId: "u1", fromOrg: "org-a", reason: "x", actor: admin)
        }
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
    }

    @MainActor @Test func viewModelAddsAndReportsErrors() async throws {
        let (services, _, _) = makeServices()
        let model = MembershipsViewModel(service: services.memberships, orgService: services.orgs,
                                         userService: services.users, actor: admin)
        await model.load()
        #expect(model.candidates(for: "org-a").map(\.id) == ["u2"])
        #expect(await model.add(userId: "u2", toOrg: "org-a", role: .cashier, reason: "x"))
        #expect(model.candidates(for: "org-a").isEmpty)
        #expect(await model.add(userId: "u2", toOrg: "org-a", role: .cashier, reason: "x") == false)
        #expect(model.errorMessage != nil)
    }
}
