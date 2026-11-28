//
//  RemoteConfigKeyDefinitionTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@Suite("FeatureFlag catalogue tests")
struct FeatureFlagCatalogueTests {

    @Test("Scalar flags expose their compiled default via value")
    func scalarDefaults() {
        guard case .string(let def) = FeatureFlag.minAppVersion.value else {
            Issue.record("expected a string value for min_app_version")
            return
        }
        #expect(def == "1.0.0")

        guard case .number(let def) = FeatureFlag.syncIntervalSec.value else {
            Issue.record("expected a number value for sync.interval_sec")
            return
        }
        #expect(def == 30)
    }

    @Test("Object flags carry their leaf fields and a decodable compiled default")
    func objectDefaults() {
        #expect(FeatureFlag.billing.objectLeafFields.map(\.jsonFieldName).contains("credit_sales"))
        guard case .objectJSON(let data) = FeatureFlag.billing.value else {
            Issue.record("expected an object value for billing")
            return
        }
        let decoded = try! JSONDecoder().decode(BillingFlags.self, from: data)
        #expect(decoded == BillingFlags.compiledDefault)
    }

    @Test("Scalar flags have no leaf fields")
    func scalarFlagsHaveNoLeafFields() {
        #expect(FeatureFlag.minAppVersion.objectLeafFields.isEmpty)
        #expect(FeatureFlag.syncIntervalSec.objectLeafFields.isEmpty)
    }

    @Test("Catalog keys are unique")
    func uniqueKeys() {
        let keys = FeatureFlag.allCases.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("Every leaf field key is unique across the whole catalogue")
    func uniqueLeafKeys() {
        let keys = FeatureFlagLeaf.allLeaves.map(\.field.key)
        #expect(Set(keys).count == keys.count)
    }
}
