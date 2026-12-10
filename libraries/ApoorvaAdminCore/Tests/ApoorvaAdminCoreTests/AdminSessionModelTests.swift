import Testing
import Foundation
import ApoorvaModels
import ApoorvaServices
@testable import ApoorvaAdminCore

@MainActor
struct AdminSessionModelTests {
    private func user(role: AppUserRole) -> AppUser {
        AppUser(id: "u1", name: "Admin", email: "a@example.com", role: role, status: "active",
                assignedOrgs: [], createdAt: Date(timeIntervalSince1970: 0))
    }

    private func makeModel(_ environment: AdminEnvironment = .debug)
        -> (AdminSessionModel, FakeUserService) {
        let users = FakeUserService()
        let model = AdminSessionModel(environment: environment, auth: FakeAuthService(), userService: users)
        model.start()
        return (model, users)
    }

    private func waitUntil(_ model: AdminSessionModel, _ matches: (AdminSessionState) -> Bool) async {
        for _ in 0..<200 where !matches(model.state) {
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func startsLoading() {
        let (model, _) = makeModel()
        #expect(model.state == .loading)
    }

    @Test func superAdminBecomesReady() async {
        let (model, users) = makeModel()
        let admin = user(role: .superAdmin)
        users.publish(admin)
        await waitUntil(model) { $0 == .ready(admin) }
        #expect(model.state == .ready(admin))
    }

    @Test func nonAdminIsDenied() async {
        let (model, users) = makeModel()
        users.publish(user(role: .manager))
        await waitUntil(model) { $0 == .denied(.notSuperAdmin) }
        #expect(model.state == .denied(.notSuperAdmin))
    }

    @Test func signedOutUserShowsSignedOut() async {
        let (model, users) = makeModel()
        users.publish(nil)
        await waitUntil(model) { $0 == .signedOut }
        #expect(model.state == .signedOut)
    }

    @Test func returnToSignInLeavesDeniedState() async {
        let (model, users) = makeModel()
        users.publish(user(role: .standard))
        await waitUntil(model) { $0 == .denied(.notSuperAdmin) }
        model.returnToSignIn()
        #expect(model.state == .signedOut)
    }

    @Test func stopsLoadingWhenAuthNeverReports() async {
        let model = AdminSessionModel(environment: .debug, auth: FakeAuthService(), userService: FakeUserService(),
                                      loadingTimeout: .milliseconds(50))
        model.start()
        await waitUntil(model) { $0 == .signedOut }
        #expect(model.state == .signedOut)
        #expect(model.errorMessage != nil)
    }

    @Test func stopsSigningInWhenProfileNeverLoads() async {
        let model = AdminSessionModel(environment: .debug, auth: FakeAuthService(), userService: FakeUserService(),
                                      loadingTimeout: .milliseconds(50))
        model.start()
        await model.signIn(email: FakeAuthService.validEmail, password: FakeAuthService.validPassword)
        #expect(model.state == .signingIn)
        await waitUntil(model) { $0 == .signedOut }
        #expect(model.state == .signedOut)
        #expect(model.errorMessage?.contains("profile") == true)
    }

    @Test func productionStartsReadOnly() {
        #expect(makeModel(.production).0.isReadOnly)
        #expect(!makeModel(.debug).0.isReadOnly)
    }

    @Test func failedSignInReportsError() async {
        let (model, _) = makeModel()
        await model.signIn(email: "wrong@example.com", password: "nope")
        #expect(model.state == .signedOut)
        #expect(model.errorMessage != nil)
    }
}
