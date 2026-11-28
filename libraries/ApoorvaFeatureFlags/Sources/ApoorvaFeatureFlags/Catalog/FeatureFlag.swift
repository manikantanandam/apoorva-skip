//
//  FeatureFlag.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// One app-level Remote Config parameter — a group whose value is a typed, `Decodable` config
/// object (e.g. `FeatureFlags.billing`), or a flat scalar (e.g.
/// `FeatureFlags.minAppVersion`). There is no per-field flag — `billing` is the only flag;
/// `BillingConfig` just happens to carry several properties. App-level only: org/store/role
/// permissioning is a separate concern (a permission matrix), not handled here. Create the matching
/// parameter in the Firebase console with this `key` after adding it here; `defaultValue` keeps the
/// app safe before the console parameter exists or has been fetched. `Value: Decodable` so
/// `AppConfig.object(_:)` can decode it straight off `JSONDecoder`. Object configs additionally
/// conform to `FeatureFlagDefaultValue` so their `defaultValue` doesn't need to be passed in by
/// hand; the two scalar flags don't, and keep the explicit-`defaultValue` initializer.
public struct FeatureFlag<Value: Decodable & Sendable>: Sendable {
    public let key: String
    public let title: String
    public let kind: RemoteConfigValueKind
    public let defaultValue: Value

    public init(key: String, title: String, kind: RemoteConfigValueKind, defaultValue: Value) {
        self.key = key
        self.title = title
        self.kind = kind
        self.defaultValue = defaultValue
    }
}

extension FeatureFlag: Equatable {
    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
}

extension FeatureFlag: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}
