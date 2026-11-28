//
//  RemoteConfigCatalogDefaults.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Builds Remote Config's compiled defaults — one entry per parameter, built explicitly (not via a
/// generic catalogue walk) since each flag's `Value` type differs.
public enum RemoteConfigCatalogDefaults {
    public static func make() -> [String: RemoteConfigDefaultValue] {
        [
            FeatureFlags.auth.key: .json(encoded(AuthConfig.defaultValue)),
            FeatureFlags.billing.key: .json(encoded(BillingConfig.defaultValue)),
            FeatureFlags.printing.key: .json(encoded(PrintingConfig.defaultValue)),
            FeatureFlags.inventory.key: .json(encoded(InventoryConfig.defaultValue)),
            FeatureFlags.insights.key: .json(encoded(InsightsConfig.defaultValue)),
            FeatureFlags.staff.key: .json(encoded(StaffConfig.defaultValue)),
            FeatureFlags.offers.key: .json(encoded(OffersConfig.defaultValue)),
            FeatureFlags.summary.key: .json(encoded(SummaryConfig.defaultValue)),
            FeatureFlags.plan.key: .json(encoded(PlanConfig.defaultValue)),
            FeatureFlags.kill.key: .json(encoded(KillConfig.defaultValue)),
            FeatureFlags.orders.key: .json(encoded(OrdersConfig.defaultValue)),
            FeatureFlags.suppliers.key: .json(encoded(SuppliersConfig.defaultValue)),
            FeatureFlags.expenses.key: .json(encoded(ExpensesConfig.defaultValue)),
            FeatureFlags.minAppVersion.key: .string(FeatureFlags.minAppVersion.defaultValue),
            FeatureFlags.syncIntervalSec.key: .number(FeatureFlags.syncIntervalSec.defaultValue)
        ]
    }

    private static func encoded<V: Encodable>(_ value: V) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
}
