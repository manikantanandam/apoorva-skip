//
//  FlagResolverAndCatalogTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

private func resolve(_ leaf: FeatureFlag<Bool>, app: [String: Bool] = [:], org: [String: Bool] = [:],
                      store: [String: Bool] = [:], role: [String: Bool] = [:]) -> FlagResolution {
    FlagResolver.resolve(leafKey: leaf.key, isAppOnly: leaf.isAppOnly,
                         compiledDefault: leaf.defaultValue, app: app, org: org, store: store, role: role)
}

struct FlagResolverTests {
    @Test func compiledDefaultWhenNothingSet() {
        #expect(resolve(.holdBills).isOn)
        #expect(resolve(.holdBills).source == .compiled)
        #expect(!resolve(.authGoogle).isOn)
    }

    @Test func lowerLevelsCanOnlyTurnOff() {
        let off = resolve(.creditSales, org: ["billing.credit_sales": true], role: ["billing.credit_sales": false])
        #expect(!off.isOn)
        #expect(off.source == .role)

        let appOff = resolve(.creditSales, app: ["billing.credit_sales": false], org: ["billing.credit_sales": true])
        #expect(!appOff.isOn)
    }

    @Test func orgCanOptIntoOffByDefaultFeatures() {
        let warranty = resolve(.warranty, org: ["billing.warranty": true])
        #expect(warranty.isOn)
        #expect(warranty.source == .org)
    }

    @Test func platformDisableBeatsOrgOptIn() {
        let warranty = resolve(.warranty, app: ["billing.warranty": false], org: ["billing.warranty": true])
        #expect(!warranty.isOn)
        #expect(warranty.source == .app)
    }

    @Test func appOnlyFlagsIgnoreOrgAndRole() {
        let result = resolve(.authEmailPassword, org: ["auth.email_password": false])
        #expect(result.isOn)
    }
}

struct RemoteConfigCatalogTests {
    @Test func includesEveryGroupAsAnObjectKey() {
        let billing = RemoteConfigCatalog.allGroups.first { $0.key == "billing" }
        #expect(billing?.kind == .object)
        #expect(billing?.objectLeafFields.map(\.jsonFieldName).contains("hold_bills") == true)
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

    /// Protects `AdminHomeView.featuresOn`, which only resolves non-app-only leaves through
    /// `FlagResolver` (bool-only) — a leaf whose group forgot to be app-only would break it.
    @Test func everyScalarFlagIsAppOnly() {
        #expect(RemoteConfigCatalog.allGroups.allSatisfy { $0.kind == .object || $0.isAppOnly })
    }

    /// Firebase Remote Config parameter keys can't contain dots — every flag's own key is the
    /// literal Remote Config parameter name, so it must be dot-free or creating it in the console
    /// fails outright.
    @Test func everyParameterKeyIsDotFree() {
        #expect(RemoteConfigCatalog.allGroups.allSatisfy { !$0.key.contains(".") })
    }

    /// Every bool leaf lives inside its group's JSON object — never a flat bool parameter of its
    /// own — so a flag's Remote Config parameter never needs its `valueType` changed later, which
    /// would silently break legacy clients reading it via `boolValue(forKey:)` without a forced update.
    @Test func everyBoolLeafBelongsToAnObjectGroup() {
        #expect(RemoteConfigCatalog.allLeaves.allSatisfy { $0.groupKey != nil && $0.jsonFieldName != nil })
    }

    /// `orders`/`suppliers`/`expenses` are standalone app modules, not a dot-namespace — each gets
    /// its own one-member group (named after itself) with a single `"enabled"` field, rather than
    /// a generic shared catch-all, since a module is the more likely place to grow a second
    /// property later (e.g. a delivery-only setting on `orders`).
    @Test func standaloneModulesAreTheirOwnGroup() {
        for leaf in [FeatureFlag<Bool>.orders, .suppliers, .expenses] {
            guard let group = RemoteConfigCatalog.allGroups.first(where: { $0.key == leaf.groupKey }) else {
                Issue.record("expected a group for \(leaf.key)")
                continue
            }
            #expect(group.objectLeafFields.count == 1)
            #expect(leaf.jsonFieldName == "enabled")
        }
    }

    @Test("Remote config value kinds list all four shapes")
    func valueKinds() {
        #expect(RemoteConfigValueKind.allCases.map(\.rawValue) == ["bool", "string", "number", "object"])
    }
}
