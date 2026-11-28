//
//  RemoteConfigKeyDefinitionTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@Suite("FeatureFlag catalogue tests")
struct FeatureFlagCatalogueTests {

    @Test("Scalar flags expose their compiled default via compiledValue")
    func scalarDefaults() {
        guard case .string(let def) = FeatureFlag<String>.minAppVersion.compiledValue else {
            Issue.record("expected a string value for min_app_version")
            return
        }
        #expect(def == "1.0.0")

        guard case .number(let def) = FeatureFlag<Double>.syncIntervalSec.compiledValue else {
            Issue.record("expected a number value for sync.interval_sec")
            return
        }
        #expect(def == 30)
    }

    @Test("Object flags carry a decodable compiled default config")
    func objectDefaults() {
        guard case .objectJSON(let data) = FeatureFlag<BillingConfig>.billing.compiledValue else {
            Issue.record("expected an object value for billing")
            return
        }
        let decoded = try! JSONDecoder().decode(BillingConfig.self, from: data)
        #expect(decoded == BillingConfig.compiledDefault)
    }

    @Test("Catalog keys are unique")
    func uniqueKeys() {
        let keys = RemoteConfigCatalog.allGroups.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("Every bool field within a config has its own overridable storage key")
    func overridableFieldsAreUnique() {
        let keys = BillingConfig.overridableFields.map(\.key)
        #expect(Set(keys).count == keys.count)
    }
}
