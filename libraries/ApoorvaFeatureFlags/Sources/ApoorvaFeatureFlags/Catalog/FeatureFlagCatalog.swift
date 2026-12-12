//
//  FeatureFlagCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config parameter, type-erased via `AnyFeatureFlag` — for Developer Settings and
/// fetch-logging purposes only, where the caller needs to iterate "every flag" without caring about
/// each one's `Value` type. Add a line here alongside any new `FeatureFlags` case.
enum FeatureFlagCatalog {
    static let entries: [AnyFeatureFlag] = [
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
        FeatureFlags.notifications,
        FeatureFlags.signedInDevices,
        FeatureFlags.language,
        FeatureFlags.signInMethods,
        FeatureFlags.receipts,
        FeatureFlags.tax,
        FeatureFlags.payments,
        FeatureFlags.backup,
        FeatureFlags.admin,
        FeatureFlags.customer,
        FeatureFlags.cashflow,
        FeatureFlags.invitations,
        FeatureFlags.help,
        FeatureFlags.design,
        FeatureFlags.inAppPurchases,
        FeatureFlags.minAppVersion,
        FeatureFlags.syncIntervalSec
    ]

    /// Remote Config's compiled defaults, one entry per parameter — each flag already carries its
    /// own `remoteConfigDefaultValue` (computed where its concrete `Value` type is known, see
    /// `FeatureFlag.swift`/`FeatureFlagDefaultValue.swift`), so this is just a walk over `entries`,
    /// not a second hand-written list.
    static func remoteConfigDefaults() -> [String: FeatureFlagValue] {
        Dictionary(uniqueKeysWithValues: entries.map { ($0.key, $0.remoteConfigDefaultValue) })
    }
}
