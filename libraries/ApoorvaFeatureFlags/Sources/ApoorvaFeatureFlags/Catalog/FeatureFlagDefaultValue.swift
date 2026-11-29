//
//  FeatureFlagDefaultValue.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A group config's own compiled-in fallback (e.g. `AuthConfig.defaultValue`). Only object
/// configs conform — each is a type built for exactly one flag, so its default is unambiguous. The
/// two scalar flags (`String`, `Double`) deliberately don't: their defaults are flag-specific, not
/// type-specific, so they keep passing `defaultValue:` explicitly. Named distinctly from
/// `RemoteConfigDefaultValue` (`RemoteConfigServicing.swift`) — that one is the raw bool/string/
/// number/json value a `RemoteConfigServicing` conformer hands back; this one is a typed config's
/// own default. Refines `Encodable` so the `FeatureFlag` initializer below can JSON-encode
/// `Value.defaultValue` into that raw `RemoteConfigDefaultValue` itself.
public protocol FeatureFlagDefaultValue: Encodable {
    static var defaultValue: Self { get }
}

public extension FeatureFlag where Value: FeatureFlagDefaultValue {
    init(key: String, title: String, kind: FeatureFlagValueKind) {
        self.init(
            key: key,
            title: title,
            kind: kind,
            defaultValue: Value.defaultValue,
            remoteConfigDefaultValue: .json((try? JSONEncoder().encode(Value.defaultValue)) ?? Data())
        )
    }
}
