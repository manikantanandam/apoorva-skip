//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config parameter, type-erased via `AnyFeatureFlag` — for Developer Settings and
/// fetch-logging purposes only, where the caller needs to iterate "every flag" without caring about
/// each one's `Value` type. Add a line here alongside any new `FeatureFlags` case.
public enum RemoteConfigCatalog {
    public static let entries: [AnyFeatureFlag] = [
        FeatureFlags.auth,
        FeatureFlags.billing,
        FeatureFlags.printing,
        FeatureFlags.inventory,
        FeatureFlags.insights,
        FeatureFlags.staff,
        FeatureFlags.offers,
        FeatureFlags.summary,
        FeatureFlags.plan,
        FeatureFlags.kill,
        FeatureFlags.orders,
        FeatureFlags.suppliers,
        FeatureFlags.expenses,
        FeatureFlags.minAppVersion,
        FeatureFlags.syncIntervalSec
    ]
}
