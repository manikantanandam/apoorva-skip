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

    /// `orders` has no dot namespace, so it's its own one-member group (not a flat key — every
    /// bool leaf lives inside its group's object), with a single `"enabled"` field rather than a
    /// field named after the flag itself — room to add a second property later.
    @Test func boolReadsOwnGroupRemoteValueForModuleFlag() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": false]))])
        let config = AppConfig(service: service)

        #expect(!config.bool(.orders))
    }

    @Test func boolFallsBackToCompiledDefaultWhenModuleGroupMissing() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.bool(.suppliers) == FeatureFlag<Bool>.suppliers.defaultValue)
    }

    @Test func boolReadsGroupedRemoteValue() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(["hold_bills": false]))])
        let config = AppConfig(service: service)

        #expect(!config.bool(.holdBills))
    }

    @Test func boolFallsBackToCompiledDefaultWhenGroupMissing() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.bool(.holdBills) == FeatureFlag<Bool>.holdBills.defaultValue)
    }

    @Test func boolFallsBackToCompiledDefaultWhenGroupMissesField() {
        let service = NoOpRemoteConfigService()
        // "billing" exists but doesn't mention "returns" — falls back to its own compiled default.
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(["hold_bills": false]))])
        let config = AppConfig(service: service)

        #expect(config.bool(.returns) == FeatureFlag<Bool>.returns.defaultValue)
    }

    @Test func objectReadsRemoteValue() {
        var remote = BillingFlags.compiledDefault
        remote.holdBills = false
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(remote))])
        let config = AppConfig(service: service)

        #expect(!config.object(FeatureFlag<BillingFlags>.billing).holdBills)
    }

    /// A partial JSON object (missing a required field) fails to decode as the concrete type, so
    /// `object(_:)` falls back to the compiled default rather than throwing.
    @Test func objectFallsBackToCompiledDefaultWhenRemoteJSONIsPartial() {
        let service = NoOpRemoteConfigService()
        service.setDefaults(["billing": .json(try! JSONEncoder().encode(["hold_bills": false]))])
        let config = AppConfig(service: service)

        #expect(config.object(FeatureFlag<BillingFlags>.billing) == BillingFlags.compiledDefault)
    }

    @Test func objectFallsBackToCompiledDefaultWhenGroupMissing() {
        let config = AppConfig(service: NoOpRemoteConfigService())

        #expect(config.object(FeatureFlag<BillingFlags>.billing) == BillingFlags.compiledDefault)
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
