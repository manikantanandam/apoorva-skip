import Testing
import Foundation
import ApoorvaModels
@testable import ApoorvaAdminCore

struct AdminAccessPolicyTests {
    private func user(role: AppUserRole, isDeleted: Bool = false) -> AppUser {
        AppUser(id: "u1", name: "Admin", email: "a@example.com", role: role, status: "active",
                assignedOrgs: [], createdAt: Date(timeIntervalSince1970: 0), isDeleted: isDeleted)
    }

    @Test func nilUserIsNotSignedIn() {
        #expect(AdminAccessPolicy().evaluate(nil) == .denied(.notSignedIn))
    }

    @Test func superAdminIsAllowed() {
        #expect(AdminAccessPolicy().evaluate(user(role: .superAdmin)) == .allowed)
    }

    @Test(arguments: [AppUserRole.standard, .admin, .manager])
    func otherRolesAreDenied(role: AppUserRole) {
        #expect(AdminAccessPolicy().evaluate(user(role: role)) == .denied(.notSuperAdmin))
    }

    @Test func deletedSuperAdminIsDenied() {
        #expect(AdminAccessPolicy().evaluate(user(role: .superAdmin, isDeleted: true)) == .denied(.accountDisabled))
    }
}
