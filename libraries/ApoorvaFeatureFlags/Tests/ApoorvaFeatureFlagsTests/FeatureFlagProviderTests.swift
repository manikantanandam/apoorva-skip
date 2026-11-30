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

    @Test func typedPropertiesReadThroughToTheManagersLiveValue() {
        let service = NoOpRemoteConfigService()
        var billing = BillingConfig.defaultValue
        billing.holdBills = false
        service.setDefaults([
            "billing": .json(try! JSONEncoder().encode(billing)),
            FeatureFlags.minAppVersion.key: .string("2.4.0"),
            FeatureFlags.syncIntervalSec.key: .number(60)
        ])
        let provider = FeatureFlagProvider(manager: FeatureFlagManager(service: service))

        #expect(!provider.billingConfig.holdBills)
        #expect(provider.minAppVersion == "2.4.0")
        #expect(provider.syncIntervalSec == 60)
    }

    @Test func typedPropertiesReflectAnOverrideSetOnTheUnderlyingManager() {
        let manager = FeatureFlagManager(service: NoOpRemoteConfigService())
        let provider = FeatureFlagProvider(manager: manager)

        var overridden = BillingConfig.defaultValue
        overridden.holdBills = false
        manager.setOverride("billing", value: .json(try! JSONEncoder().encode(overridden)))

        #expect(!provider.billingConfig.holdBills)
    }
}
