//
//  RemoteConfigCatalogDefaultsTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct RemoteConfigCatalogDefaultsTests {
    /// `min_app_version` and `sync.interval_sec` are the only flags left with a flat (non-JSON)
    /// parameter — every bool flag lives inside its group's object, even a standalone one like
    /// `orders` (its own one-member JSON group).
    @Test func buildsFlatDefaultsOnlyForScalarFlags() {
        let defaults = RemoteConfigCatalogDefaults.make()
        guard case .string(let minVersion) = defaults["min_app_version"] else {
            Issue.record("expected a string default for min_app_version")
            return
        }
        #expect(minVersion == "1.0.0")
        guard case .number(let syncInterval) = defaults["sync.interval_sec"] else {
            Issue.record("expected a number default for sync.interval_sec")
            return
        }
        #expect(syncInterval == 30)
    }

    @Test func buildsOneJSONDefaultPerStandaloneModule() {
        let defaults = RemoteConfigCatalogDefaults.make()
        for key in ["orders", "suppliers", "expenses"] {
            guard case .json(let data) = defaults[key] else {
                Issue.record("expected a json default for \(key)")
                continue
            }
            let fields = try! JSONDecoder().decode([String: Bool].self, from: data)
            #expect(fields == ["enabled": true])
        }
    }

    @Test func buildsOneJSONDefaultPerGroup() {
        let defaults = RemoteConfigCatalogDefaults.make()
        guard case .json(let data) = defaults["billing"] else {
            Issue.record("expected a json default for the billing group")
            return
        }
        let decoded = try! JSONDecoder().decode(BillingConfig.self, from: data)
        #expect(decoded == BillingConfig.compiledDefault)

        // No flat "billing.hold_bills" key exists — Remote Config rejects dots in parameter names.
        #expect(defaults["billing.hold_bills"] == nil)
    }
}

struct RemoteConfigJSONRoundTripTests {
    @Test func groupDefaultRoundTripsThroughJSONValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["test.group": .json(try! JSONEncoder().encode(["enabled": true]))])

        let decoded = service.jsonValue(forKey: "test.group", as: [String: Bool].self)
        #expect(decoded == ["enabled": true])
    }

    @Test func missingKeyReturnsNil() {
        let service = NoOpRemoteConfigService()
        #expect(service.jsonValue(forKey: "missing", as: [String: Bool].self) == nil)
    }
}
