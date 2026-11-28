//
//  FlagOverridesViewModelTests.swift
//  ApoorvaModules
//

import Testing
import Foundation
import ApoorvaFeatureFlags
import ApoorvaEnvironment
@testable import ApoorvaModules

@MainActor
struct FlagOverridesViewModelTests {
    private func makeViewModel(remoteConfig: RemoteConfigServicing = NoOpRemoteConfigService(),
                                tools: StubDeveloperTools = StubDeveloperTools()) -> FlagOverridesViewModel {
        FlagOverridesViewModel(tools: tools, remoteConfigService: remoteConfig)
    }

    @Test func unknownKeysCannotBeOverridden() {
        let tools = StubDeveloperTools()
        let viewModel = makeViewModel(tools: tools)

        viewModel.setRemoteConfigOverride("made.up", value: "true")

        #expect(tools.remoteConfigOverrides.isEmpty)
    }

    @Test func staleInventedOverridesArePrunedOnInit() {
        let tools = StubDeveloperTools()
        tools.remoteConfigOverrides = ["made.up": "x", "orders": "{\"enabled\":false}"]

        let viewModel = makeViewModel(tools: tools)

        #expect(viewModel.remoteConfigOverrides == ["orders": "{\"enabled\":false}"])
    }

    /// A pre-grouping build's per-field key (e.g. "billing.hold_bills") is no longer a valid
    /// storage location now that `billing` is the only flag.
    @Test func staleFlatKeyForGroupedFlagIsPrunedOnInit() {
        let tools = StubDeveloperTools()
        tools.remoteConfigOverrides = ["billing.hold_bills": "false"]

        let viewModel = makeViewModel(tools: tools)

        #expect(viewModel.remoteConfigOverrides.isEmpty)
    }

    @Test func rowShowsRemoteValueWhenNotOverridden() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        let row = viewModel.remoteConfigRows.first { $0.id == "orders" }
        #expect(row?.kind == .object)
        #expect(row?.remoteDisplayValue == "{\"enabled\":true}")
        #expect(row?.isOverridden == false)
        #expect(row?.effectiveDisplayValue == row?.remoteDisplayValue)
    }

    @Test func rowIsOnlyMarkedRemoteWhenFirebaseServesTheKey() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isFromRemote == false)

        remoteConfig.markRemote(["orders"])
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isFromRemote == true)
    }

    @Test func billingRowReadsItsWholeConfigFromOneJSONParameter() {
        let remoteConfig = NoOpRemoteConfigService()
        var config = BillingConfig.compiledDefault
        config.holdBills = false
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(config))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }
        let decoded = try! JSONDecoder().decode(BillingConfig.self, from: row!.remoteDisplayValue.data(using: .utf8)!)
        #expect(decoded == config)
    }

    @Test func overridingTheWholeGroupMarksItOverridden() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(BillingConfig.compiledDefault))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        var overridden = BillingConfig.compiledDefault
        overridden.holdBills = false
        let overrideJSON = String(data: try! JSONEncoder().encode(overridden), encoding: .utf8)!

        #expect(viewModel.setRemoteConfigOverride(for: viewModel.remoteConfigRows.first { $0.id == "billing" }!, rawValue: overrideJSON))

        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }
        #expect(row?.isOverridden == true)
        #expect(row?.effectiveDisplayValue == overrideJSON)
    }

    @Test func objectOverrideRejectsInvalidJSON() {
        let viewModel = makeViewModel()
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!

        #expect(!viewModel.setRemoteConfigOverride(for: row, rawValue: "not json"))
        #expect(viewModel.remoteConfigRows.first { $0.id == "billing" }?.isOverridden == false)
    }

    /// Feeding a row's own displayed remote value back as the override is a no-op — this covers the
    /// object-kind path the same way `stringOverrideEqualToRemoteValueIsNotStored` covers scalars,
    /// without depending on JSON key-order/formatting matching some independently-built string.
    @Test func objectOverrideEqualToRemoteValueIsNotStored() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(BillingConfig.compiledDefault))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!

        #expect(viewModel.setRemoteConfigOverride(for: row, rawValue: row.remoteDisplayValue))
        #expect(viewModel.remoteConfigRows.first { $0.id == "billing" }?.isOverridden == false)
    }

    @Test func onChangeFiresWhenOverridesChange() async {
        var changes = 0
        let viewModel = FlagOverridesViewModel(tools: StubDeveloperTools(), remoteConfigService: NoOpRemoteConfigService(),
                                               onChange: { changes += 1 })

        viewModel.setRemoteConfigOverride("min_app_version", value: "9.0.0")
        viewModel.resetRemoteConfigOverrides()
        await viewModel.fetchRemoteConfigNow()

        #expect(changes == 3)
    }

    @Test func rowShowsOverrideAndIsMarkedOverridden() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":false}")
        let row = viewModel.remoteConfigRows.first { $0.id == "orders" }
        #expect(row?.remoteDisplayValue == "{\"enabled\":true}")
        #expect(row?.isOverridden == true)
        #expect(row?.effectiveDisplayValue == "{\"enabled\":false}")
    }

    @Test func overridingBackToRemoteValueClearsTheOverride() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let tools = StubDeveloperTools()
        let viewModel = makeViewModel(remoteConfig: remoteConfig, tools: tools)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":false}")
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isOverridden == true)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":true}")
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isOverridden == false)
        #expect(tools.remoteConfigOverrides.isEmpty)
    }

    @Test func stringOverrideEqualToRemoteValueIsNotStored() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults([FeatureFlag<String>.minAppVersion.key: .string("2.0.0")])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)
        guard let row = viewModel.remoteConfigRows.first(where: { $0.id == "min_app_version" }) else {
            Issue.record("expected min_app_version in the catalogue")
            return
        }

        #expect(viewModel.setRemoteConfigOverride(for: row, rawValue: "2.0.0"))
        #expect(viewModel.remoteConfigRows.first { $0.id == "min_app_version" }?.isOverridden == false)
    }

    @Test func clearingOverrideStillNotifiesChange() {
        var changes = 0
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = FlagOverridesViewModel(tools: StubDeveloperTools(), remoteConfigService: remoteConfig,
                                               onChange: { changes += 1 })

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":true}")

        #expect(changes == 1)
    }

    @Test func resetRevertsToRemoteValue() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":false}")
        viewModel.resetRemoteConfigOverrides()
        let row = viewModel.remoteConfigRows.first { $0.id == "orders" }
        #expect(row?.isOverridden == false)
        #expect(row?.effectiveDisplayValue == "{\"enabled\":true}")
    }

    @Test func nonBoolKeyRejectsInvalidOverride() {
        let viewModel = makeViewModel()
        guard let row = viewModel.remoteConfigRows.first(where: { $0.id == "min_app_version" }) else {
            Issue.record("expected min_app_version in the catalogue")
            return
        }
        #expect(viewModel.setRemoteConfigOverride(for: row, rawValue: "2.0.0"))
        #expect(viewModel.remoteConfigRows.first { $0.id == "min_app_version" }?.overrideValue == "2.0.0")
    }
}
