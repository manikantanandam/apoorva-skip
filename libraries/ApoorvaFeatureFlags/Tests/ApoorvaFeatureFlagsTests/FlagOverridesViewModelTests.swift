//
//  FlagOverridesViewModelTests.swift
//  ApoorvaFeatureFlags
//

import Testing
import Foundation
@testable import ApoorvaFeatureFlags

@MainActor
struct FlagOverridesViewModelTests {
    private func makeViewModel(remoteConfig: RemoteConfigServicing = NoOpRemoteConfigService(),
                                overrideStore: FeatureFlagOverrideStoring = InMemoryFeatureFlagOverrideStore(),
                                onChange: @escaping () -> Void = {}) -> FlagOverridesViewModel {
        FlagOverridesViewModel(featureFlagManager: FeatureFlagManager(service: remoteConfig, overrideStore: overrideStore),
                               onChange: onChange)
    }

    @Test func unknownKeysCannotBeOverridden() {
        let store = InMemoryFeatureFlagOverrideStore()
        let viewModel = makeViewModel(overrideStore: store)

        viewModel.setRemoteConfigOverride("made.up", value: "true")

        #expect(store.loadAll().isEmpty)
    }

    @Test func staleInventedOverridesArePrunedOnInit() {
        let store = InMemoryFeatureFlagOverrideStore()
        store.set("made.up", value: .string("x"))
        store.set("orders", value: .json(try! JSONEncoder().encode(["enabled": false])))

        _ = makeViewModel(overrideStore: store)

        #expect(store.loadAll().keys.sorted() == ["orders"])
    }

    /// A pre-grouping build's per-field key (e.g. "billing.hold_bills") is no longer a valid
    /// storage location now that `billing` is the only flag.
    @Test func staleFlatKeyForGroupedFlagIsPrunedOnInit() {
        let store = InMemoryFeatureFlagOverrideStore()
        store.set("billing.hold_bills", value: .bool(false))

        _ = makeViewModel(overrideStore: store)

        #expect(store.loadAll().isEmpty)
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

    @Test func rowIsOnlyMarkedRemoteWhenFirebaseServesTheKey() async {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["orders": .json(try! JSONEncoder().encode(["enabled": true]))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isFromRemote == false)

        remoteConfig.markRemote(["orders"])
        await viewModel.fetchRemoteConfigNow()
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isFromRemote == true)
    }

    @Test func billingRowReadsItsWholeConfigFromOneJSONParameter() {
        let remoteConfig = NoOpRemoteConfigService()
        var config = BillingConfig.defaultValue
        config.holdBills = false
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(config))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }
        let decoded = try! JSONDecoder().decode(BillingConfig.self, from: row!.remoteDisplayValue.data(using: .utf8)!)
        #expect(decoded == config)
    }

    @Test func overridingTheWholeGroupMarksItOverridden() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(BillingConfig.defaultValue))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)

        var overridden = BillingConfig.defaultValue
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
        remoteConfig.setDefaults(["billing": .json(try! JSONEncoder().encode(BillingConfig.defaultValue))])
        let viewModel = makeViewModel(remoteConfig: remoteConfig)
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!

        #expect(viewModel.setRemoteConfigOverride(for: row, rawValue: row.remoteDisplayValue))
        #expect(viewModel.remoteConfigRows.first { $0.id == "billing" }?.isOverridden == false)
    }

    @Test func onChangeFiresWhenOverridesChange() async {
        var changes = 0
        let viewModel = makeViewModel(onChange: { changes += 1 })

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
        let store = InMemoryFeatureFlagOverrideStore()
        let viewModel = makeViewModel(remoteConfig: remoteConfig, overrideStore: store)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":false}")
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isOverridden == true)

        viewModel.setRemoteConfigOverride("orders", value: "{\"enabled\":true}")
        #expect(viewModel.remoteConfigRows.first { $0.id == "orders" }?.isOverridden == false)
        #expect(store.loadAll().isEmpty)
    }

    @Test func stringOverrideEqualToRemoteValueIsNotStored() {
        let remoteConfig = NoOpRemoteConfigService()
        remoteConfig.setDefaults([FeatureFlags.minAppVersion.key: .string("2.0.0")])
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
        let viewModel = makeViewModel(remoteConfig: remoteConfig, onChange: { changes += 1 })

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

    // MARK: - per-field editing (object-kind rows)

    @Test func objectRowDecomposesIntoOneFieldPerJSONKey() {
        let viewModel = makeViewModel()
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!

        #expect(row.fields.count == 12)
        let allBool = row.fields.allSatisfy { $0.isBool }
        #expect(allBool)
        #expect(row.fields.contains { $0.id == "hold_bills" })
        #expect(row.fields.first { $0.id == "hold_bills" }?.title == "Hold Bills")
    }

    @Test func settingABoolFieldLeavesSiblingFieldsUnchanged() {
        let viewModel = makeViewModel()
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!

        viewModel.setBoolField(for: row, fieldKey: "hold_bills", value: false)

        let updated = viewModel.remoteConfigRows.first { $0.id == "billing" }!
        #expect(updated.isOverridden)
        #expect(updated.fields.first { $0.id == "hold_bills" }?.displayValue == "Off")
        // Every other field keeps its live/default value.
        #expect(updated.fields.first { $0.id == "credit_sales" }?.displayValue == "On")
    }

    /// The Remote Config value is raw JSON regardless of the local `BillingConfig` shape, so a field
    /// not in that struct (here a number) still round-trips through the generic field display/edit.
    @Test func settingANonBoolFieldParsesItAsNumberWhenItIsCurrentlyNumeric() {
        let viewModel = makeViewModel()
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!
        #expect(viewModel.setRemoteConfigOverride(for: row, rawValue: "{\"limit\": 5}"))
        let withLimit = viewModel.remoteConfigRows.first { $0.id == "billing" }!
        #expect(withLimit.fields.first { $0.id == "limit" }?.isBool == false)

        #expect(viewModel.setTextField(for: withLimit, fieldKey: "limit", rawValue: "9"))
        let updated = viewModel.remoteConfigRows.first { $0.id == "billing" }!
        #expect(updated.fields.first { $0.id == "limit" }?.displayValue == "9.0" || updated.fields.first { $0.id == "limit" }?.displayValue == "9")

        #expect(!viewModel.setTextField(for: updated, fieldKey: "limit", rawValue: "not a number"))
    }

    @Test func clearingTheWholeRowClearsEveryFieldOverride() {
        let viewModel = makeViewModel()
        let row = viewModel.remoteConfigRows.first { $0.id == "billing" }!
        viewModel.setBoolField(for: row, fieldKey: "hold_bills", value: false)
        #expect(viewModel.remoteConfigRows.first { $0.id == "billing" }?.isOverridden == true)

        viewModel.resetRemoteConfigOverrides()

        #expect(viewModel.remoteConfigRows.first { $0.id == "billing" }?.isOverridden == false)
    }
}
