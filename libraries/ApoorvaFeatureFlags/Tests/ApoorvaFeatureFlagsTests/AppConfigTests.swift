//
//  AppConfigTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

struct AppConfigTests {
    @Test func stringFallsBackToCompiledDefaultWhenNoRemoteValue() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.minAppVersion == "1.0.0")
    }

    @Test func stringReturnsRemoteValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlag<String>.minAppVersion.key: .string("2.4.0")])
        let config = AppConfig(service: service)

        #expect(config.minAppVersion == "2.4.0")
    }

    /// `orders` has no dot namespace — its own one-field config, `{"enabled": Bool}`, rather than a
    /// field named after the flag itself — room to add a second property later.
    @Test func objectReadsOwnConfigForModuleFlag() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": false]))])
        let config = AppConfig(service: service)

        #expect(!config.object(FeatureFlag<OrdersConfig>.orders).enabled)
    }

    @Test func objectFallsBackToCompiledDefaultWhenModuleConfigMissing() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.object(FeatureFlag<SuppliersConfig>.suppliers) == SuppliersConfig.compiledDefault)
    }

    @Test func objectReadsRemoteValue() {
        var remote = BillingConfig.compiledDefault
        remote.holdBills = false
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(remote))])
        let config = AppConfig(service: service)

        #expect(!config.object(FeatureFlag<BillingConfig>.billing).holdBills)
    }

    /// A partial JSON object (missing a required field) fails to decode as the concrete type, so
    /// `object(_:)` falls back to the compiled default rather than throwing.
    @Test func objectFallsBackToCompiledDefaultWhenRemoteJSONIsPartial() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(["hold_bills": false]))])
        let config = AppConfig(service: service)

        #expect(config.object(FeatureFlag<BillingConfig>.billing) == BillingConfig.compiledDefault)
    }

    @Test func objectFallsBackToCompiledDefaultWhenGroupMissing() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.object(FeatureFlag<BillingConfig>.billing) == BillingConfig.compiledDefault)
    }

    @Test func numberFallsBackToCompiledDefaultWhenNoRemoteValue() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.number(.syncIntervalSec) == 30)
    }

    @Test func numberReadsRemoteValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults([FeatureFlag<Double>.syncIntervalSec.key: .number(60)])
        let config = AppConfig(service: service)

        #expect(config.number(.syncIntervalSec) == 60)
    }
}
