//
//  FeatureFlagCatalogueTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@Suite("FeatureFlag catalogue tests")
struct FeatureFlagCatalogueTests {

    @Test("Scalar flags expose their compiled default directly")
    func scalarDefaults() {
        #expect(FeatureFlag<String>.minAppVersion.defaultValue == "1.0.0")
        #expect(FeatureFlag<Double>.syncIntervalSec.defaultValue == 30)
    }

    @Test("Object flags carry a decodable compiled default config")
    func objectDefaults() {
        #expect(FeatureFlag<BillingConfig>.billing.defaultValue == BillingConfig.compiledDefault)
    }

    @Test("Catalog keys are unique")
    func uniqueKeys() {
        let keys = RemoteConfigCatalog.entries.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("trueFieldCount counts bool properties currently on")
    func trueFieldCount() {
        var config = BillingConfig.compiledDefault
        config.warranty = true // compiled default ships off; flip it on for this check
        #expect(config.trueFieldCount == 8)
        config.creditSales = false
        #expect(config.trueFieldCount == 7)
    }
}
