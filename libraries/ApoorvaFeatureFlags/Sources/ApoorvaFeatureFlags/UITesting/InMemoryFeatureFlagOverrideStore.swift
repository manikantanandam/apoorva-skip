//
//  InMemoryFeatureFlagOverrideStore.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Ephemeral `FeatureFlagOverrideStoring` — the default for `FeatureFlagProvider` so a plain
/// `FeatureFlagProvider(service:)` never touches real persistence (tests, previews, call sites that
/// don't care about overrides). Production composes `UserDefaultsFeatureFlagOverrideStore` explicitly.
public final class InMemoryFeatureFlagOverrideStore: FeatureFlagOverrideStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var overrides: [String: FeatureFlagValue] = [:]

    public init() {}

    public func loadAll() -> [String: FeatureFlagValue] {
        lock.lock(); defer { lock.unlock() }
        return overrides
    }

    public func set(_ key: String, value: FeatureFlagValue?) {
        lock.lock(); defer { lock.unlock() }
        overrides[key] = value
    }

    public func clearAll() {
        lock.lock(); defer { lock.unlock() }
        overrides = [:]
    }
}
