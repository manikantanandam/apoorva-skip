//
//  FeatureFlagProvider.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// One catalogue flag, fully resolved: its live value (remote, or the compiled default if Remote
/// Config has nothing for it yet) plus any local override on top. For "list every flag" UIs
/// (Developer Settings) — see `FeatureFlagProvider.allFlags`.
public struct ResolvedFeatureFlag: Identifiable, Sendable {
    public let key: String
    public let title: String
    public let kind: FeatureFlagValueKind
    public let liveValue: FeatureFlagValue
    public let isFromRemote: Bool
    public let overrideValue: FeatureFlagValue?

    public var id: String { key }
    public var isOverridden: Bool { overrideValue != nil }
    /// The override, if set, else the live value — what callers should actually treat as "the" value.
    public var value: FeatureFlagValue { overrideValue ?? liveValue }
}

/// The one read path for app-level Remote Config — typed (`object(_:)`/`string(_:)`/`number(_:)`) and
/// raw (`get(_:)`/`allFlags`). Every catalogue flag's compiled default is loaded at init;
/// `fetchAndActivate()` re-reads the whole catalogue from `service` afterwards. Local overrides are
/// layered on top of whichever of those is current and persisted via `FeatureFlagOverrideStoring` —
/// never synced. Built once by the app container; `@MainActor` since every known call site already
/// reads it from the main actor (`AppSession`, `AppCoordinator`).
@MainActor
public final class FeatureFlagProvider {
    private let service: RemoteConfigServicing
    private let overrideStore: FeatureFlagOverrideStoring
    private var liveValues: [String: FeatureFlagValue]
    private var remoteKeys: Set<String> = []
    private var overrides: [String: FeatureFlagValue]

    public init(service: RemoteConfigServicing, overrideStore: FeatureFlagOverrideStoring = InMemoryFeatureFlagOverrideStore()) {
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
    }

    /// Fetches from the remote provider, then re-reads every catalogue key so `get(_:)`/`allFlags`
    /// reflect the newly-activated config.
    public func fetchAndActivate() async throws {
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
    }

    /// Reads one entry's current value directly from `service`, by kind. `stringValue` works for any
    /// Remote Config value type (same as the Firebase console), so an object-kind entry's raw JSON
    /// text comes back that way too.
    private static func liveValue(for entry: AnyFeatureFlag, service: RemoteConfigServicing) -> FeatureFlagValue {
        switch entry.kind {
        case .bool: return .bool(service.boolValue(forKey: entry.key))
        case .string: return .string(service.stringValue(forKey: entry.key) ?? "")
        case .number: return .number(service.numberValue(forKey: entry.key) ?? 0)
        case .object: return .json(Data((service.stringValue(forKey: entry.key) ?? "{}").utf8))
        }
    }

    /// The resolved value for any catalogue key — the override if one is set, else the live/default
    /// value. `nil` only for a key that isn't in the catalogue at all.
    public func get(_ key: String) -> FeatureFlagValue? {
        guard let live = liveValues[key] else { return nil }
        return overrides[key] ?? live
    }

    /// Every catalogue flag, fully resolved — for Developer Settings or any other "list every flag" UI.
    public var allFlags: [ResolvedFeatureFlag] {
        FeatureFlagCatalog.entries.map { entry in
            ResolvedFeatureFlag(
                key: entry.key,
                title: entry.title,
                kind: entry.kind,
                liveValue: liveValues[entry.key] ?? entry.remoteConfigDefaultValue,
                isFromRemote: remoteKeys.contains(entry.key),
                overrideValue: overrides[entry.key]
            )
        }
    }

    /// Sets (or, with `value: nil`, clears) a local override for `key`. Ignored for a key not in the
    /// catalogue. A value equal to the current live value clears the override instead of storing a
    /// redundant one.
    public func setOverride(_ key: String, value: FeatureFlagValue?) {
        guard let live = liveValues[key] else { return }
        let stored = (value == live) ? nil : value
        overrides[key] = stored
        overrideStore.set(key, value: stored)
    }

    public func clearOverrides() {
        overrides = [:]
        overrideStore.clearAll()
    }

    /// The decoded config for a whole group — `JSONDecoder`-decoded straight into whatever `Value`
    /// type the caller's `FeatureFlag` declares, falling back to `flag.defaultValue` if there's no
    /// remote value yet or it fails to decode.
    public func object<V: Decodable>(_ flag: FeatureFlag<V>) -> V {
        if case .json(let data) = get(flag.key), let decoded = try? JSONDecoder().decode(V.self, from: data) {
            return decoded
        }
        return flag.defaultValue
    }

    public func string(_ flag: FeatureFlag<String>) -> String {
        if case .string(let value) = get(flag.key) { return value }
        return flag.defaultValue
    }

    public func number(_ flag: FeatureFlag<Double>) -> Double {
        if case .number(let value) = get(flag.key) { return value }
        return flag.defaultValue
    }

    /// Minimum supported app version; below it the app shows the force-update screen.
    public var minAppVersion: String { string(FeatureFlags.minAppVersion) }
}
