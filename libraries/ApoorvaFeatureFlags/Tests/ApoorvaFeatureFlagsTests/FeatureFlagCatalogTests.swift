//
//  FeatureFlagCatalogTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct FeatureFlagCatalogTests {
    @Test func includesEveryGroupAsAnObjectKey() {
        let billing = FeatureFlagCatalog.entries.first { $0.key == "billing" }
        #expect(billing?.kind == .object)
    }

    @Test func minAppVersionIsInTheCatalogue() {
        #expect(FeatureFlagCatalog.entries.contains { $0.key == FeatureFlags.minAppVersion.key })
        #expect(FeatureFlags.minAppVersion.kind == .string)
        #expect(FeatureFlags.minAppVersion.defaultValue == "1.0.0")
    }

    /// Firebase Remote Config parameter keys can't contain dots — every flag's own key is the
    /// literal Remote Config parameter name, so it must be dot-free or creating it in the console
    /// fails outright.
    @Test func everyParameterKeyIsDotFree() {
        #expect(FeatureFlagCatalog.entries.allSatisfy { !$0.key.contains(".") })
    }

    @Test func catalogueKeysAreUnique() {
        let keys = FeatureFlagCatalog.entries.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("Remote config value kinds list all four shapes")
    func valueKinds() {
        #expect(FeatureFlagValueKind.allCases.map(\.rawValue) == ["bool", "string", "number", "object"])
    }

    /// `min_app_version` and `sync_interval_sec` are the only flags with a flat (non-JSON)
    /// remote config default — every object config, even a standalone one like `orders` (its own
    /// one-field group), encodes to JSON.
    @Test func remoteConfigDefaultsBuildFlatDefaultsOnlyForScalarFlags() {
        let defaults = FeatureFlagCatalog.remoteConfigDefaults()
        guard case .string(let minVersion) = defaults[FeatureFlags.minAppVersion.key] else {
            Issue.record("expected a string default for \(FeatureFlags.minAppVersion.key)")
            return
        }
        #expect(minVersion == "1.0.0")
        guard case .number(let syncInterval) = defaults[FeatureFlags.syncIntervalSec.key] else {
            Issue.record("expected a number default for \(FeatureFlags.syncIntervalSec.key)")
            return
        }
        #expect(syncInterval == 30)
    }

    @Test func remoteConfigDefaultsBuildOneJSONDefaultPerStandaloneModule() {
        let defaults = FeatureFlagCatalog.remoteConfigDefaults()
        for key in [FeatureFlags.orders.key, FeatureFlags.suppliers.key, FeatureFlags.expenses.key] {
            guard case .json(let data) = defaults[key] else {
                Issue.record("expected a json default for \(key)")
                continue
            }
            let fields = try! JSONDecoder().decode([String: Bool].self, from: data)
            #expect(fields == ["enabled": true])
        }
    }

    @Test func remoteConfigDefaultsBuildOneJSONDefaultPerGroup() {
        let defaults = FeatureFlagCatalog.remoteConfigDefaults()
        guard case .json(let data) = defaults[FeatureFlags.billing.key] else {
            Issue.record("expected a json default for the billing group")
            return
        }
        let decoded = try! JSONDecoder().decode(BillingConfig.self, from: data)
        #expect(decoded == BillingConfig.defaultValue)
    }
}
