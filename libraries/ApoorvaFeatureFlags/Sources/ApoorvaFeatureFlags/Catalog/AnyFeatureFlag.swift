//
//  AnyFeatureFlag.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A `FeatureFlag<Value>` with its `Value` erased — exposes only the parts that don't vary by
/// type (`key`, `title`, `kind`, `remoteConfigDefaultValue`), so code that needs to iterate "every
/// flag" (fetch logging, pruning stale override keys, the Developer Settings list, building Remote
/// Config's compiled defaults) doesn't need a generic/existential catalogue walk just to read those
/// fields. `FeatureFlag` already stores them as plain, non-generic properties, so conformance is
/// automatic.
public protocol AnyFeatureFlag: Sendable {
    var key: String { get }
    var title: String { get }
    var kind: FeatureFlagValueKind { get }
    var remoteConfigDefaultValue: FeatureFlagValue { get }
}

extension FeatureFlag: AnyFeatureFlag {}
