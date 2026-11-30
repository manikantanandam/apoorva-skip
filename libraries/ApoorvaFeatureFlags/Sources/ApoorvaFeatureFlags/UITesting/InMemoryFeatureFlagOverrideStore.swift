//
//  InMemoryFeatureFlagOverrideStore.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Ephemeral `FeatureFlagOverrideStoring` — the default for `FeatureFlagManager` so a plain
/// `FeatureFlagManager(service:)` never touches real persistence (tests, previews, call sites that
/// don't care about overrides). Production composes `UserDefaultsFeatureFlagOverrideStore` explicitly.
final class InMemoryFeatureFlagOverrideStore: FeatureFlagOverrideStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var overrides: [String: FeatureFlagValue] = [:]

    init() {}

    func loadAll() -> [String: FeatureFlagValue] {
        lock.lock(); defer { lock.unlock() }
        return overrides
    }

    func set(_ key: String, value: FeatureFlagValue?) {
        lock.lock(); defer { lock.unlock() }
        overrides[key] = value
    }

    func clearAll() {
        lock.lock(); defer { lock.unlock() }
        overrides = [:]
    }
}
