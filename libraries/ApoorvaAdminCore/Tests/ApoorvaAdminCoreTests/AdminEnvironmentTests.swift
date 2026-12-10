import Testing
@testable import ApoorvaAdminCore

struct AdminEnvironmentTests {
    @Test func onlyProductionRequiresStrictConfirmation() {
        #expect(AdminEnvironment.production.requiresStrictConfirmation)
        #expect(!AdminEnvironment.staging.requiresStrictConfirmation)
        #expect(!AdminEnvironment.emulator.requiresStrictConfirmation)
    }

    @Test func onlyEmulatorHasLocalHost() {
        #expect(AdminEnvironment.emulator.emulatorHost?.port == 8080)
        #expect(AdminEnvironment.production.emulatorHost == nil)
        #expect(AdminEnvironment.staging.emulatorHost == nil)
    }
}
