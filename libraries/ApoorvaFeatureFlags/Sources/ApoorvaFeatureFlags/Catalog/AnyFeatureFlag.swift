//
//  AnyFeatureFlag.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A `FeatureFlag<Value>` with its `Value` erased — exposes only the parts that don't vary by
/// type (`key`, `title`, `kind`), so code that needs to iterate "every flag" (fetch logging,
/// pruning stale override keys, the Developer Settings list) doesn't need a generic/existential
/// catalogue walk just to read those three fields. `FeatureFlag` already stores them as plain,
/// non-generic properties, so conformance is automatic.
public protocol AnyFeatureFlag {
    var key: String { get }
    var title: String { get }
    var kind: RemoteConfigValueKind { get }
}

extension FeatureFlag: AnyFeatureFlag {}
