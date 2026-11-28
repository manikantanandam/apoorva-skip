//
//  FlagResolverAndCatalogTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct FlagResolverTests {
    @Test func compiledDefaultWhenNothingSet() {
        let onByDefault = FlagResolver.resolve(leafKey: "billing.hold_bills", isAppOnly: false, compiledDefault: true)
        #expect(onByDefault.isOn)
        #expect(onByDefault.source == .compiled)

        let offByDefault = FlagResolver.resolve(leafKey: "auth.google", isAppOnly: true, compiledDefault: false)
        #expect(!offByDefault.isOn)
    }

    @Test func lowerLevelsCanOnlyTurnOff() {
        let off = FlagResolver.resolve(leafKey: "billing.credit_sales", isAppOnly: false, compiledDefault: true,
                                       org: ["billing.credit_sales": true], role: ["billing.credit_sales": false])
        #expect(!off.isOn)
        #expect(off.source == .role)

        let appOff = FlagResolver.resolve(leafKey: "billing.credit_sales", isAppOnly: false, compiledDefault: true,
                                          app: ["billing.credit_sales": false], org: ["billing.credit_sales": true])
        #expect(!appOff.isOn)
    }

    @Test func orgCanOptIntoOffByDefaultFeatures() {
        let warranty = FlagResolver.resolve(leafKey: "billing.warranty", isAppOnly: false, compiledDefault: false,
                                            org: ["billing.warranty": true])
        #expect(warranty.isOn)
        #expect(warranty.source == .org)
    }

    @Test func platformDisableBeatsOrgOptIn() {
        let warranty = FlagResolver.resolve(leafKey: "billing.warranty", isAppOnly: false, compiledDefault: false,
                                            app: ["billing.warranty": false], org: ["billing.warranty": true])
        #expect(!warranty.isOn)
        #expect(warranty.source == .app)
    }

    @Test func appOnlyFlagsIgnoreOrgAndRole() {
        let result = FlagResolver.resolve(leafKey: "auth.email_password", isAppOnly: true, compiledDefault: true,
                                          org: ["auth.email_password": false])
        #expect(result.isOn)
    }
}

struct RemoteConfigCatalogTests {
    @Test func includesEveryGroupAsAnObjectKey() {
        let billing = RemoteConfigCatalog.allGroups.first { $0.key == "billing" }
        #expect(billing?.kind == .object)
    }

    @Test func minAppVersionIsInTheCatalogue() {
        #expect(RemoteConfigCatalog.allGroups.contains { $0.key == FeatureFlag<String>.minAppVersion.key })
        #expect(FeatureFlag<String>.minAppVersion.kind == .string)
        #expect(FeatureFlag<String>.minAppVersion.isAppOnly)
        guard case .string(let def) = FeatureFlag<String>.minAppVersion.compiledValue else {
            Issue.record("expected a string value")
            return
        }
        #expect(def == "1.0.0")
    }

    @Test func everyScalarFlagIsAppOnly() {
        #expect(RemoteConfigCatalog.allGroups.allSatisfy { $0.kind == .object || $0.isAppOnly })
    }

    /// Firebase Remote Config parameter keys can't contain dots — every flag's own key is the
    /// literal Remote Config parameter name, so it must be dot-free or creating it in the console
    /// fails outright.
    @Test func everyParameterKeyIsDotFree() {
        #expect(RemoteConfigCatalog.allGroups.allSatisfy { !$0.key.contains(".") })
    }

    /// `orders`/`suppliers`/`expenses` are standalone app modules, not a dot-namespace — each gets
    /// its own one-field config (named after itself) with a single `"enabled"` field, rather than a
    /// generic shared catch-all, since a module is the more likely place to grow a second property
    /// later (e.g. a delivery-only setting on `orders`).
    @Test func standaloneModulesHaveASingleEnabledField() {
        #expect(OrdersConfig.overridableFields.map(\.key) == ["orders"])
        #expect(SuppliersConfig.overridableFields.map(\.key) == ["suppliers"])
        #expect(ExpensesConfig.overridableFields.map(\.key) == ["expenses"])
    }

    @Test("Remote config value kinds list all four shapes")
    func valueKinds() {
        #expect(RemoteConfigValueKind.allCases.map(\.rawValue) == ["bool", "string", "number", "object"])
    }
}
