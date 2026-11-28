//
//  RemoteConfigCatalogTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct RemoteConfigCatalogTests {
    @Test func includesEveryGroupAsAnObjectKey() {
        let billing = RemoteConfigCatalog.entries.first { $0.key == "billing" }
        #expect(billing?.kind == .object)
    }

    @Test func minAppVersionIsInTheCatalogue() {
        #expect(RemoteConfigCatalog.entries.contains { $0.key == FeatureFlag<String>.minAppVersion.key })
        #expect(FeatureFlag<String>.minAppVersion.kind == .string)
        #expect(FeatureFlag<String>.minAppVersion.defaultValue == "1.0.0")
    }

    /// Firebase Remote Config parameter keys can't contain dots — every flag's own key is the
    /// literal Remote Config parameter name, so it must be dot-free or creating it in the console
    /// fails outright.
    @Test func everyParameterKeyIsDotFree() {
        #expect(RemoteConfigCatalog.entries.allSatisfy { !$0.key.contains(".") })
    }

    @Test func catalogueKeysAreUnique() {
        let keys = RemoteConfigCatalog.entries.map(\.key)
        #expect(Set(keys).count == keys.count)
    }

    @Test("Remote config value kinds list all four shapes")
    func valueKinds() {
        #expect(RemoteConfigValueKind.allCases.map(\.rawValue) == ["bool", "string", "number", "object"])
    }
}
