//
//  FlagResolverEdgeCaseTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@Suite("FlagResolver Edge Case Tests")
struct FlagResolverEdgeCaseTests {

    @Test("Opt-in fields ship off (billing.warranty, auth.google)")
    func compiledOff() {
        #expect(!BillingConfig.compiledDefault.warranty)
        #expect(!AuthConfig.compiledDefault.google)
    }

    @Test("App value overrides the compiled default for app-only fields")
    func appOnlyOverride() {
        let result = FlagResolver.resolve(leafKey: "auth.google", isAppOnly: true, compiledDefault: false,
                                          app: ["auth.google": true], org: ["auth.google": false])
        #expect(result.isOn)
        #expect(result.source == .app)
    }

    @Test("Store can switch a field off and wins the source over later role")
    func storeThenRole() {
        let result = FlagResolver.resolve(leafKey: "billing.returns", isAppOnly: false, compiledDefault: true,
                                          store: ["billing.returns": false], role: ["billing.returns": false])
        #expect(!result.isOn)
        #expect(result.source == .store)
    }

    @Test("Role switches off when the store left it on")
    func roleOff() {
        let result = FlagResolver.resolve(leafKey: "billing.returns", isAppOnly: false, compiledDefault: true,
                                          store: ["billing.returns": true], role: ["billing.returns": false])
        #expect(!result.isOn)
        #expect(result.source == .role)
    }

    @Test("Store and role cannot switch an off field on")
    func lowerLevelsCannotEnable() {
        let result = FlagResolver.resolve(leafKey: "billing.warranty", isAppOnly: false, compiledDefault: false,
                                          store: ["billing.warranty": true], role: ["billing.warranty": true])
        #expect(!result.isOn)
        #expect(result.source == .compiled)
    }

    @Test("Org value equal to the current value changes nothing")
    func orgSameValue() {
        let result = FlagResolver.resolve(leafKey: "billing.returns", isAppOnly: false, compiledDefault: true,
                                          org: ["billing.returns": true])
        #expect(result.isOn)
        #expect(result.source == .compiled)
    }

    @Test("Org opt-in is blocked when the app explicitly sets the field off")
    func orgOptInBlockedByApp() {
        let result = FlagResolver.resolve(leafKey: "billing.warranty", isAppOnly: false, compiledDefault: false,
                                          app: ["billing.warranty": false], org: ["billing.warranty": true])
        #expect(!result.isOn)
        #expect(result.source == .app)
    }

    @Test("Org cannot re-enable what the app turned off even for default-on fields")
    func orgCannotReenable() {
        let result = FlagResolver.resolve(leafKey: "billing.returns", isAppOnly: false, compiledDefault: true,
                                          app: ["billing.returns": false], org: ["billing.returns": true])
        #expect(!result.isOn)
        #expect(result.source == .app)
    }

    @Test("Org opt-in on then store switches it off")
    func orgOnStoreOff() {
        let result = FlagResolver.resolve(leafKey: "billing.warranty", isAppOnly: false, compiledDefault: false,
                                          org: ["billing.warranty": true], store: ["billing.warranty": false])
        #expect(!result.isOn)
        #expect(result.source == .store)
    }

    @Test("FlagResolution and source compare by value")
    func equality() {
        let resolve = { FlagResolver.resolve(leafKey: "orders", isAppOnly: false, compiledDefault: true) }
        #expect(resolve() == resolve())
        #expect(FlagSource.allCasesRawValues == ["compiled", "app", "org", "store", "role"])
    }
}

private extension FlagSource {
    static var allCasesRawValues: [String] {
        [FlagSource.compiled, .app, .org, .store, .role].map(\.rawValue)
    }
}
