//
//  FlagResolverEdgeCaseTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@Suite("FeatureFlag<Bool> & FlagResolver Edge Case Tests")
struct FlagResolverEdgeCaseTests {

    @Test("Leaf titles are declared explicitly, not derived")
    func titles() {
        #expect(FeatureFlag<Bool>.orders.title == "Orders")
        #expect(FeatureFlag<Bool>.creditSales.title == "Billing · Credit Sales")
        #expect(FeatureFlag<String>.minAppVersion.title == "Min App Version")
    }

    @Test("Leaf keys are unique")
    func uniqueLeafKeys() {
        let keys = RemoteConfigCatalog.allLeaves.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("Only auth, kill and scalar flags are app-only")
    func appOnly() {
        #expect(FeatureFlag<Bool>.authGoogle.isAppOnly)
        #expect(FeatureFlag<Bool>.killSyncWrites.isAppOnly)
        #expect(FeatureFlag<String>.minAppVersion.isAppOnly)
        #expect(!FeatureFlag<Bool>.creditSales.isAppOnly)
        #expect(!FeatureFlag<Bool>.orders.isAppOnly)
    }

    @Test("Opt-in flags ship off")
    func compiledOff() {
        for leaf in [FeatureFlag<Bool>.warranty, .bluetoothPrinting, .killSyncWrites, .authGoogle, .authApple, .authPhoneOTP] {
            #expect(!leaf.defaultValue)
        }
    }

    @Test("App value overrides the compiled default for app-only flags")
    func appOnlyOverride() {
        let leaf = FeatureFlag<Bool>.authGoogle
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          app: ["auth.google": true], org: ["auth.google": false])
        #expect(result.isOn)
        #expect(result.source == .app)
    }

    @Test("Store can switch a flag off and wins the source over later role")
    func storeThenRole() {
        let leaf = FeatureFlag<Bool>.returns
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          store: ["billing.returns": false], role: ["billing.returns": false])
        #expect(!result.isOn)
        #expect(result.source == .store)
    }

    @Test("Role switches off when the store left it on")
    func roleOff() {
        let leaf = FeatureFlag<Bool>.returns
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          store: ["billing.returns": true], role: ["billing.returns": false])
        #expect(!result.isOn)
        #expect(result.source == .role)
    }

    @Test("Store and role cannot switch an off flag on")
    func lowerLevelsCannotEnable() {
        let leaf = FeatureFlag<Bool>.warranty
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          store: ["billing.warranty": true], role: ["billing.warranty": true])
        #expect(!result.isOn)
        #expect(result.source == .compiled)
    }

    @Test("Org value equal to the current value changes nothing")
    func orgSameValue() {
        let leaf = FeatureFlag<Bool>.returns
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          org: ["billing.returns": true])
        #expect(result.isOn)
        #expect(result.source == .compiled)
    }

    @Test("Org opt-in is blocked when the app explicitly sets the flag off")
    func orgOptInBlockedByApp() {
        let leaf = FeatureFlag<Bool>.warranty
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          app: ["billing.warranty": false], org: ["billing.warranty": true])
        #expect(!result.isOn)
        #expect(result.source == .app)
    }

    @Test("Org cannot re-enable what the app turned off even for default-on flags")
    func orgCannotReenable() {
        let leaf = FeatureFlag<Bool>.returns
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          app: ["billing.returns": false], org: ["billing.returns": true])
        #expect(!result.isOn)
        #expect(result.source == .app)
    }

    @Test("Org opt-in on then store switches it off")
    func orgOnStoreOff() {
        let leaf = FeatureFlag<Bool>.warranty
        let result = FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                                          compiledDefault: leaf.defaultValue,
                                          org: ["billing.warranty": true], store: ["billing.warranty": false])
        #expect(!result.isOn)
        #expect(result.source == .store)
    }

    @Test("FlagResolution and source compare by value")
    func equality() {
        let leaf = FeatureFlag<Bool>.orders
        let resolve = { FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly, compiledDefault: leaf.defaultValue) }
        #expect(resolve() == resolve())
        #expect(FlagSource.allCasesRawValues == ["compiled", "app", "org", "store", "role"])
    }
}

private extension FlagSource {
    static var allCasesRawValues: [String] {
        [FlagSource.compiled, .app, .org, .store, .role].map(\.rawValue)
    }
}
