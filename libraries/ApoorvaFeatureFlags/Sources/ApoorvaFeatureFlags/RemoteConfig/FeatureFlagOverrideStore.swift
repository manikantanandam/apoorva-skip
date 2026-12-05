//
//  FeatureFlagOverrideStore.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Persists local feature-flag overrides, keyed by Remote Config key. Never synced — callers (e.g.
/// Developer Settings) gate who can set an override; this type just stores whatever it's given.
protocol FeatureFlagOverrideStoring: Sendable {
    func loadAll() -> [String: FeatureFlagValue]
    /// `nil` removes the override for `key`.
    func set(_ key: String, value: FeatureFlagValue?)
    func clearAll()
}

/// `UserDefaults`-backed persistence for local overrides. Values are stored as prefixed raw strings
/// (`"b:true"`, `"s:hello"`, `"n:30"`, `"j:{...}"`) so every `FeatureFlagValue` case round-trips
/// through a single string-keyed dictionary.
final class UserDefaultsFeatureFlagOverrideStore: FeatureFlagOverrideStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let lock = NSLock()
    private let storageKey = "apoorva.featureFlags.overrides"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func loadAll() -> [String: FeatureFlagValue] {
        lock.lock(); defer { lock.unlock() }
        return loadRaw().compactMapValues(Self.decode)
    }

    // Stored as a JSON string: `UserDefaults.dictionary(forKey:)` is unavailable in Skip on Android.
    private func loadRaw() -> [String: String] {
        guard let json = defaults.string(forKey: storageKey),
              let data = json.data(using: .utf8),
              let raw = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return raw
    }

    func set(_ key: String, value: FeatureFlagValue?) {
        lock.lock(); defer { lock.unlock() }
        var raw = loadRaw()
        raw[key] = value.map(Self.encode)
        guard let data = try? JSONEncoder().encode(raw),
              let json = String(data: data, encoding: .utf8) else { return }
        defaults.set(json, forKey: storageKey)
    }

    func clearAll() {
        lock.lock(); defer { lock.unlock() }
        defaults.removeObject(forKey: storageKey)
    }

    private static func encode(_ value: FeatureFlagValue) -> String {
        switch value {
        case .bool(let value): return "b:\(value)"
        case .string(let value): return "s:\(value)"
        case .number(let value): return "n:\(value)"
        case .json(let data): return "j:\(String(data: data, encoding: .utf8) ?? "{}")"
        }
    }

    private static func decode(_ raw: String) -> FeatureFlagValue? {
        guard let separator = raw.firstIndex(of: ":") else { return nil }
        let payload = String(raw[raw.index(after: separator)...])
        switch raw[raw.startIndex] {
        case "b": return Bool(payload).map(FeatureFlagValue.bool)
        case "s": return .string(payload)
        case "n": return Double(payload).map(FeatureFlagValue.number)
        case "j": return .json(Data(payload.utf8))
        default: return nil
        }
    }
}
