//
//  FeatureFlagProviderTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@MainActor
struct FeatureFlagProviderTests {
    @Test func typedPropertiesFallBackToCompiledDefaultsWhenNoRemoteValue() {
        let provider = FeatureFlagProvider(manager: FeatureFlagManager(service: NoOpRemoteConfigService()))

        #expect(provider.billingConfig == BillingConfig.defaultValue)
        #expect(provider.suppliersConfig == SuppliersConfig.defaultValue)
        #expect(provider.minAppVersion == "1.0.0")
        #expect(provider.syncIntervalSec == 30)
    }

    @Test func typedPropertiesReadThroughToTheManagersLiveValue() throws {
        let service = NoOpRemoteConfigService()
        var billing = BillingConfig.defaultValue
        billing.holdBills = false
        service.setDefaults([
            "billing": .json(try JSONEncoder().encode(billing)),
            FeatureFlags.minAppVersion.key: .string("2.4.0"),
            FeatureFlags.syncIntervalSec.key: .number(60)
        ])
        let provider = FeatureFlagProvider(manager: FeatureFlagManager(service: service))

        #expect(!provider.billingConfig.holdBills)
        #expect(provider.minAppVersion == "2.4.0")
        #expect(provider.syncIntervalSec == 60)
    }

    @Test func typedPropertiesReflectAnOverrideSetOnTheUnderlyingManager() throws {
        let manager = FeatureFlagManager(service: NoOpRemoteConfigService())
        let provider = FeatureFlagProvider(manager: manager)

        var overridden = BillingConfig.defaultValue
        overridden.holdBills = false
        manager.setOverride("billing", value: .json(try JSONEncoder().encode(overridden)))

        #expect(!provider.billingConfig.holdBills)
    }

    @Test func notificationsAreDisabledByDefaultAndEnabledWhenSeeded() {
        #expect(!FeatureFlagProvider.test().notificationsConfig.enabled)
        #expect(FeatureFlagProvider.test(notifications: NotificationsConfig(enabled: true)).notificationsConfig.enabled)
    }

    // MARK: - test(...)

    @Test func testFactoryDefaultsToCompiledValuesWhenNothingIsPassed() {
        let provider = FeatureFlagProvider.test()

        #expect(provider.billingConfig == BillingConfig.defaultValue)
        #expect(provider.ordersConfig == OrdersConfig.defaultValue)
        #expect(provider.minAppVersion == FeatureFlags.minAppVersion.defaultValue)
        #expect(provider.syncIntervalSec == FeatureFlags.syncIntervalSec.defaultValue)
    }

    @Test func testFactorySeedsOnlyThePassedValues() {
        var orders = OrdersConfig.defaultValue
        orders.enabled = false
        let provider = FeatureFlagProvider.test(orders: orders, minAppVersion: "9.0.0")

        #expect(!provider.ordersConfig.enabled)
        #expect(provider.minAppVersion == "9.0.0")
        // Untouched configs still fall back to their compiled defaults.
        #expect(provider.billingConfig == BillingConfig.defaultValue)
    }

    // MARK: - live(isUITesting:)

    @Test func liveUITestingProviderServesCompiledDefaults() {
        let provider = FeatureFlagProvider.live(isUITesting: true)

        #expect(provider.billingConfig == BillingConfig.defaultValue)
        #expect(provider.minAppVersion == FeatureFlags.minAppVersion.defaultValue)
    }

    // MARK: - fetchAndActivate / makeOverridesView

    @Test func fetchAndActivateDelegatesToTheManager() async throws {
        try await FeatureFlagProvider.test().fetchAndActivate()
    }

    @Test func makeOverridesViewBuildsWithoutCrashing() {
        _ = FeatureFlagProvider.test().makeOverridesView(onChange: {})
    }
}
