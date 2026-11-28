//
//  RemoteConfigCatalogDefaults.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Builds Remote Config's compiled defaults directly from `FeatureFlag.allCases` — one entry per
/// Remote Config parameter, object-kind flags included, so there's no separate bucketing step.
public enum RemoteConfigCatalogDefaults {
    public static func make() -> [String: RemoteConfigDefaultValue] {
        Dictionary(uniqueKeysWithValues: FeatureFlag.allCases.map { ($0.key, $0.value.asDefaultValue) })
    }
}
