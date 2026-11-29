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
/// `AppConfig.object(_:)` can decode it straight off `JSONDecoder`. `remoteConfigDefaultValue` is
/// `defaultValue` re-expressed as the `RemoteConfigDefaultValue` Firebase's `setDefaults(_:)` wants
/// (`.json` for an object config, `.string`/`.number` for a scalar) — computed once here, at the
/// one place each flag's concrete `Value` type is known, instead of a separate catalogue-wide pass
/// that would otherwise have to re-derive it per flag. Object configs conform to
/// `FeatureFlagDefaultValue` so neither `defaultValue` nor `remoteConfigDefaultValue` needs to be
/// passed in by hand (see `FeatureFlagDefaultValue.swift`); the two scalar flags use the
/// `String`/`Double`-specific initializers below instead.
public struct FeatureFlag<Value: Decodable & Sendable>: Sendable {
    public let key: String
    public let title: String
    public let kind: FeatureFlagValueKind
    public let defaultValue: Value
    public let remoteConfigDefaultValue: RemoteConfigDefaultValue

    public init(
        key: String,
        title: String,
        kind: FeatureFlagValueKind,
        defaultValue: Value,
        remoteConfigDefaultValue: RemoteConfigDefaultValue
    ) {
        self.key = key
        self.title = title
        self.kind = kind
        self.defaultValue = defaultValue
        self.remoteConfigDefaultValue = remoteConfigDefaultValue
    }
}

public extension FeatureFlag where Value == String {
    init(key: String, title: String, kind: FeatureFlagValueKind, defaultValue: String) {
        self.init(key: key, title: title, kind: kind, defaultValue: defaultValue, remoteConfigDefaultValue: .string(defaultValue))
    }
}

public extension FeatureFlag where Value == Double {
    init(key: String, title: String, kind: FeatureFlagValueKind, defaultValue: Double) {
        self.init(key: key, title: title, kind: kind, defaultValue: defaultValue, remoteConfigDefaultValue: .number(defaultValue))
    }
}

extension FeatureFlag: Equatable {
    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
}

extension FeatureFlag: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}
