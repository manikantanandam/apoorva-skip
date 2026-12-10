import Testing
import Foundation
@testable import ApoorvaAdminCore

struct AdminEnvironmentTests {
    @Test func onlyProductionRequiresStrictConfirmation() {
        #expect(AdminEnvironment.production.requiresStrictConfirmation)
        #expect(!AdminEnvironment.debug.requiresStrictConfirmation)
    }

    @Test func environmentsMapToTheIosPlists() {
        #expect(AdminEnvironment.debug.firebasePlistName == "GoogleService-Info-debug")
        #expect(AdminEnvironment.production.firebasePlistName == "GoogleService-Info-production")
    }

    @Test func storeDefaultsToDebugAndPersistsSelection() throws {
        let suite = "AdminEnvironmentTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AdminEnvironmentStore(defaults: defaults)
        #expect(store.current == .debug)
        store.current = .production
        #expect(AdminEnvironmentStore(defaults: defaults).current == .production)
    }

    @Test func storeIgnoresUnknownStoredValue() throws {
        let suite = "AdminEnvironmentTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set("emulator", forKey: "apoorva.admin.environment")
        #expect(AdminEnvironmentStore(defaults: defaults).current == .debug)
    }
}
