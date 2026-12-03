//
//  FeatureFlagManager.swift
//  ApoorvaFeatureFlags
//

import Foundation
import Observation

/// One catalogue flag, fully resolved: its live value (remote, or the compiled default if Remote
/// Config has nothing for it yet) plus any local override on top. For "list every flag" UIs
/// (Developer Settings) — see `FeatureFlagManager.allFlags`.
struct ResolvedFeatureFlag: Identifiable, Sendable {
    let key: String
    let title: String
    let kind: FeatureFlagValueKind
    let liveValue: FeatureFlagValue
    let isFromRemote: Bool
    let overrideValue: FeatureFlagValue?

    var id: String { key }
    var isOverridden: Bool { overrideValue != nil }
    /// The override, if set, else the live value — what callers should actually treat as "the" value.
    var value: FeatureFlagValue { overrideValue ?? liveValue }
}

/// The one read path for app-level Remote Config — typed (`object(_:)`/`string(_:)`/`number(_:)`) and
/// raw (`get(_:)`/`allFlags`). Every catalogue flag's compiled default is loaded at init;
/// `fetchAndActivate()` re-reads the whole catalogue from `service` afterwards. Local overrides are
/// layered on top of whichever of those is current and persisted via `FeatureFlagOverrideStoring` —
/// never synced. Built once by the app container; `@MainActor` since every known call site already
/// reads it from the main actor (`AppSession`, `AppCoordinator`).
@MainActor @Observable
final class FeatureFlagManager {
    private let service: RemoteConfigServicing
    private let overrideStore: FeatureFlagOverrideStoring
    private var liveValues: [String: FeatureFlagValue]
    private var remoteKeys: Set<String> = []
    private var overrides: [String: FeatureFlagValue]

    init(service: RemoteConfigServicing, overrideStore: FeatureFlagOverrideStoring = InMemoryFeatureFlagOverrideStore()) {
        self.service = service
        self.overrideStore = overrideStore
        let liveValues = Dictionary(uniqueKeysWithValues: FeatureFlagCatalog.entries.map { ($0.key, $0.remoteConfigDefaultValue) })
        self.liveValues = liveValues
        // Overrides may only target keys that currently exist; drop any invented/retired keys
        // persisted by an older build (e.g. a pre-grouping per-field key).
        let loaded = overrideStore.loadAll()
        var valid = loaded
        for key in loaded.keys where liveValues[key] == nil {
            valid[key] = nil
            overrideStore.set(key, value: nil)
        }
        self.overrides = valid
        // Reads whatever `service` already has (e.g. `setDefaults` applied before construction) so a
        // caller doesn't need to call `fetchAndActivate()` just to see values that were already there.
        refreshLiveValues()
    }

    /// Fetches from the remote provider, then re-reads every catalogue key so `get(_:)`/`allFlags`
    /// reflect the newly-activated config.
    func fetchAndActivate() async throws {
        try await service.fetchAndActivate()
        refreshLiveValues()
    }

    private func refreshLiveValues() {
        for entry in FeatureFlagCatalog.entries {
            liveValues[entry.key] = Self.liveValue(for: entry, service: service)
            if service.isRemoteValue(forKey: entry.key) {
                remoteKeys.insert(entry.key)
            } else {
                remoteKeys.remove(entry.key)
            }
        }
        pruneOverridesMatchingLive()
    }

    /// Drops any persisted override that's now equal to the live value — e.g. one stored under an
    /// older build (before `.json` comparison became key-order-independent), or a remote value that
    /// has since changed to match what was overridden. Without this, a stale-but-equal override would
    /// stay marked "Overridden" forever since `setOverride`'s equality check only runs when a new
    /// value is actively set, not on load or re-fetch.
    private func pruneOverridesMatchingLive() {
        for (key, overrideValue) in overrides where overrideValue == liveValues[key] {
            overrides[key] = nil
            overrideStore.set(key, value: nil)
        }
    }

    /// Reads one entry's current value directly from `service`, by kind. `stringValue` works for any
    /// Remote Config value type (same as the Firebase console), so an object-kind entry's raw JSON
    /// text comes back that way too.
    private static func liveValue(for entry: AnyFeatureFlag, service: RemoteConfigServicing) -> FeatureFlagValue {
        switch entry.kind {
        case .bool: return .bool(service.boolValue(forKey: entry.key))
        case .string:
            guard let value = service.stringValue(forKey: entry.key) else { return entry.remoteConfigDefaultValue }
            return .string(value)
        case .number:
            guard let value = service.numberValue(forKey: entry.key) else { return entry.remoteConfigDefaultValue }
            return .number(value)
        case .object:
            guard let value = service.stringValue(forKey: entry.key) else { return entry.remoteConfigDefaultValue }
            return .json(Data(value.utf8))
        }
    }

    /// The resolved value for any catalogue key — the override if one is set and distinct from the
    /// live value, else the live/default value. `nil` only for a key that isn't in the catalogue.
    func get(_ key: String) -> FeatureFlagValue? {
        guard let live = liveValues[key] else { return nil }
        return effectiveOverride(key, live: live) ?? live
    }

    /// Every catalogue flag, fully resolved — for Developer Settings or any other "list every flag" UI.
    var allFlags: [ResolvedFeatureFlag] {
        FeatureFlagCatalog.entries.map { entry in
            let live = liveValues[entry.key] ?? entry.remoteConfigDefaultValue
            return ResolvedFeatureFlag(
                key: entry.key,
                title: entry.title,
                kind: entry.kind,
                liveValue: live,
                isFromRemote: remoteKeys.contains(entry.key),
                overrideValue: effectiveOverride(entry.key, live: live)
            )
        }
    }

    /// The stored override for `key`, unless it's equal to `live` — computed fresh on every read so
    /// "Overridden" never lags behind a value that now matches live, regardless of when `overrides`
    /// was last pruned (see `pruneOverridesMatchingLive`).
    private func effectiveOverride(_ key: String, live: FeatureFlagValue) -> FeatureFlagValue? {
        guard let override = overrides[key], override != live else { return nil }
        return override
    }

    /// Sets (or, with `value: nil`, clears) a local override for `key`. Ignored for a key not in the
    /// catalogue. A value equal to the current live value clears the override instead of storing a
    /// redundant one.
    func setOverride(_ key: String, value: FeatureFlagValue?) {
        guard let live = liveValues[key] else { return }
        let stored = (value == live) ? nil : value
        overrides[key] = stored
        overrideStore.set(key, value: stored)
    }

    func clearOverrides() {
        overrides = [:]
        overrideStore.clearAll()
    }

    /// The decoded config for a whole group — `JSONDecoder`-decoded straight into whatever `Value`
    /// type the caller's `FeatureFlag` declares, falling back to `flag.defaultValue` if there's no
    /// remote value yet or it fails to decode.
    func object<V: Decodable>(_ flag: FeatureFlag<V>) -> V {
        if case .json(let data) = get(flag.key), let decoded = try? JSONDecoder().decode(V.self, from: data) {
            return decoded
        }
        return flag.defaultValue
    }

    func string(_ flag: FeatureFlag<String>) -> String {
        if case .string(let value) = get(flag.key) { return value }
        return flag.defaultValue
    }

    func number(_ flag: FeatureFlag<Double>) -> Double {
        if case .number(let value) = get(flag.key) { return value }
        return flag.defaultValue
    }

    /// Minimum supported app version; below it the app shows the force-update screen.
    var minAppVersion: String { string(FeatureFlags.minAppVersion) }
}
