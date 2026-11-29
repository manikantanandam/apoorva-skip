//
//  FeatureFlagProviderTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@MainActor
struct FeatureFlagProviderTests {
    @Test func stringFallsBackToCompiledDefaultWhenNoRemoteValue() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        #expect(config.minAppVersion == "1.0.0")
    }

    @Test func stringReturnsRemoteValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlags.minAppVersion.key: .string("2.4.0")])
        let config = FeatureFlagProvider(service: service)

        #expect(config.minAppVersion == "2.4.0")
    }

    /// `orders` has no dot namespace — its own one-field config, `{"enabled": Bool}`, rather than a
    /// field named after the flag itself — room to add a second property later.
    @Test func objectReadsOwnConfigForModuleFlag() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": false]))])
        let config = FeatureFlagProvider(service: service)

        #expect(!config.object(FeatureFlags.orders).enabled)
    }

    @Test func objectFallsBackToCompiledDefaultWhenModuleConfigMissing() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        #expect(config.object(FeatureFlags.suppliers) == SuppliersConfig.defaultValue)
    }

    @Test func objectReadsRemoteValue() {
        var remote = BillingConfig.defaultValue
        remote.holdBills = false
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(remote))])
        let config = FeatureFlagProvider(service: service)

        #expect(!config.object(FeatureFlags.billing).holdBills)
    }

    /// A partial JSON object (missing a required field) fails to decode as the concrete type, so
    /// `object(_:)` falls back to the compiled default rather than throwing.
    @Test func objectFallsBackToCompiledDefaultWhenRemoteJSONIsPartial() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(["hold_bills": false]))])
        let config = FeatureFlagProvider(service: service)

        #expect(config.object(FeatureFlags.billing) == BillingConfig.defaultValue)
    }

    @Test func objectFallsBackToCompiledDefaultWhenGroupMissing() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        #expect(config.object(FeatureFlags.billing) == BillingConfig.defaultValue)
    }

    @Test func numberFallsBackToCompiledDefaultWhenNoRemoteValue() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        #expect(config.number(FeatureFlags.syncIntervalSec) == 30)
    }

    @Test func numberReadsRemoteValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlags.syncIntervalSec.key: .number(60)])
        let config = FeatureFlagProvider(service: service)

        #expect(config.number(FeatureFlags.syncIntervalSec) == 60)
    }

    // MARK: - get(_:) / allFlags

    @Test func getReturnsTheResolvedValueByRawKey() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlags.syncIntervalSec.key: .number(45)])
        let config = FeatureFlagProvider(service: service)

        #expect(config.get(FeatureFlags.syncIntervalSec.key) == .number(45))
        #expect(config.get("not.a.real.key") == nil)
    }

    @Test func allFlagsCoversEveryCatalogueEntry() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        #expect(config.allFlags.count == FeatureFlagCatalog.entries.count)
        #expect(config.allFlags.contains { $0.key == FeatureFlags.billing.key })
    }

    // MARK: - overrides

    @Test func overrideWinsOverLiveValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlags.syncIntervalSec.key: .number(30)])
        let config = FeatureFlagProvider(service: service)

        config.setOverride(FeatureFlags.syncIntervalSec.key, value: .number(90))

        #expect(config.number(FeatureFlags.syncIntervalSec) == 90)
        #expect(config.allFlags.first { $0.key == FeatureFlags.syncIntervalSec.key }?.isOverridden == true)
    }

    @Test func settingOverrideEqualToLiveValueClearsIt() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlags.syncIntervalSec.key: .number(30)])
        let config = FeatureFlagProvider(service: service)

        config.setOverride(FeatureFlags.syncIntervalSec.key, value: .number(90))
        config.setOverride(FeatureFlags.syncIntervalSec.key, value: .number(30))

        #expect(config.allFlags.first { $0.key == FeatureFlags.syncIntervalSec.key }?.isOverridden == false)
    }

    @Test func unknownKeyCannotBeOverridden() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())

        config.setOverride("not.a.real.key", value: .bool(true))

        #expect(config.get("not.a.real.key") == nil)
    }

    @Test func clearOverridesRemovesEveryOverride() {
        let config = FeatureFlagProvider(service: NoOpRemoteConfigService())
        config.setOverride(FeatureFlags.syncIntervalSec.key, value: .number(90))

        config.clearOverrides()

        #expect(config.allFlags.allSatisfy { !$0.isOverridden })
    }

    @Test func overridesPersistThroughTheInjectedStore() {
        let store = InMemoryFeatureFlagOverrideStore()
        let first = FeatureFlagProvider(service: NoOpRemoteConfigService(), overrideStore: store)
        first.setOverride(FeatureFlags.syncIntervalSec.key, value: .number(90))

        let second = FeatureFlagProvider(service: NoOpRemoteConfigService(), overrideStore: store)

        #expect(second.number(FeatureFlags.syncIntervalSec) == 90)
    }

    @Test func staleOverrideKeysArePrunedOnInit() {
        let store = InMemoryFeatureFlagOverrideStore()
        store.set("made.up", value: .string("x"))

        _ = FeatureFlagProvider(service: NoOpRemoteConfigService(), overrideStore: store)

        #expect(store.loadAll().isEmpty)
    }

    @Test func fetchAndActivateRefreshesEveryEntry() async throws {
        let service = NoOpRemoteConfigService()
        let config = FeatureFlagProvider(service: service)
        #expect(config.number(FeatureFlags.syncIntervalSec) == 30)

        service.setDefaults([FeatureFlags.syncIntervalSec.key: .number(90)])
        try await config.fetchAndActivate()

        #expect(config.number(FeatureFlags.syncIntervalSec) == 90)
    }
}
