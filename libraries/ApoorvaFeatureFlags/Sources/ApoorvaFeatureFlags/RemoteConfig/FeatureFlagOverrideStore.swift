//
//  FeatureFlagOverrideStore.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Persists local feature-flag overrides, keyed by Remote Config key. Never synced — callers (e.g.
/// Developer Settings) gate who can set an override; this type just stores whatever it's given.
public protocol FeatureFlagOverrideStoring: Sendable {
    func loadAll() -> [String: FeatureFlagValue]
    /// `nil` removes the override for `key`.
    func set(_ key: String, value: FeatureFlagValue?)
    func clearAll()
}

/// `UserDefaults`-backed persistence for local overrides. Values are stored as prefixed raw strings
/// (`"b:true"`, `"s:hello"`, `"n:30"`, `"j:{...}"`) so every `FeatureFlagValue` case round-trips
/// through a single string-keyed dictionary.
public final class UserDefaultsFeatureFlagOverrideStore: FeatureFlagOverrideStoring, @unchecked Sendable {
    private let defaults: UserDefaults
    private let lock = NSLock()
    private let storageKey = "apoorva.featureFlags.overrides"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func loadAll() -> [String: FeatureFlagValue] {
        lock.lock(); defer { lock.unlock() }
        let raw = defaults.dictionary(forKey: storageKey) as? [String: String] ?? [:]
        return raw.compactMapValues(Self.decode)
    }

    public func set(_ key: String, value: FeatureFlagValue?) {
        lock.lock(); defer { lock.unlock() }
        var raw = defaults.dictionary(forKey: storageKey) as? [String: String] ?? [:]
        raw[key] = value.map(Self.encode)
        defaults.set(raw, forKey: storageKey)
    }

    public func clearAll() {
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
