//
//  RemoteConfigCoverageTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct RemoteConfigCoverageTests {
    @Test func noOpReturnsDefaultsByType() async throws {
        let service = NoOpRemoteConfigService()
        try await service.fetchAndActivate()
        #expect(!service.boolValue(forKey: "b"))
        #expect(service.stringValue(forKey: "s") == nil)
        #expect(service.numberValue(forKey: "n") == nil)

        service.setDefaults(["b": .bool(true), "s": .string("x"), "n": .number(2), "j": .string("not json")])
        #expect(service.boolValue(forKey: "b"))
        #expect(service.stringValue(forKey: "s") == "x")
        #expect(service.numberValue(forKey: "n") == 2)
        #expect(service.jsonValue(forKey: "j", as: [String: Bool].self) == nil)
        // Wrong-typed lookups fall through to the zero value.
        #expect(!service.boolValue(forKey: "s"))
        #expect(service.stringValue(forKey: "b") == nil)
        #expect(service.numberValue(forKey: "s") == nil)
    }

    @Test func markRemoteControlsIsRemoteValue() {
        let service = NoOpRemoteConfigService()
        #expect(!service.isRemoteValue(forKey: "k"))
        service.markRemote(["k"])
        #expect(service.isRemoteValue(forKey: "k"))
    }

    @Test @MainActor func featureFlagProviderFetchDelegates() async throws {
        try await FeatureFlagProvider(service: NoOpRemoteConfigService()).fetchAndActivate()
    }

    @Test func catalogDefaultsCoverEveryKind() {
        let defaults = FeatureFlagCatalog.remoteConfigDefaults()
        #expect(defaults.count == FeatureFlagCatalog.entries.count)
        for entry in FeatureFlagCatalog.entries {
            let value = defaults[entry.key]
            switch (entry.kind, value) {
            case (.bool, .bool?), (.string, .string?), (.number, .number?), (.object, .json?): break
            default: Issue.record("unexpected default type for \(entry.key)")
            }
        }
    }
}
