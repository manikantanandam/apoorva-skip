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
}
