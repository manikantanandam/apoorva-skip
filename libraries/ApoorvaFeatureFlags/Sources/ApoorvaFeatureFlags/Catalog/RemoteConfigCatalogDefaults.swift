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
            FeatureFlags.auth.key: .json(encoded(AuthConfig.compiledDefault)),
            FeatureFlags.billing.key: .json(encoded(BillingConfig.compiledDefault)),
            FeatureFlags.printing.key: .json(encoded(PrintingConfig.compiledDefault)),
            FeatureFlags.inventory.key: .json(encoded(InventoryConfig.compiledDefault)),
            FeatureFlags.insights.key: .json(encoded(InsightsConfig.compiledDefault)),
            FeatureFlags.staff.key: .json(encoded(StaffConfig.compiledDefault)),
            FeatureFlags.offers.key: .json(encoded(OffersConfig.compiledDefault)),
            FeatureFlags.summary.key: .json(encoded(SummaryConfig.compiledDefault)),
            FeatureFlags.plan.key: .json(encoded(PlanConfig.compiledDefault)),
            FeatureFlags.kill.key: .json(encoded(KillConfig.compiledDefault)),
            FeatureFlags.orders.key: .json(encoded(OrdersConfig.compiledDefault)),
            FeatureFlags.suppliers.key: .json(encoded(SuppliersConfig.compiledDefault)),
            FeatureFlags.expenses.key: .json(encoded(ExpensesConfig.compiledDefault)),
            FeatureFlags.minAppVersion.key: .string(FeatureFlags.minAppVersion.defaultValue),
            FeatureFlags.syncIntervalSec.key: .number(FeatureFlags.syncIntervalSec.defaultValue)
        ]
    }

    private static func encoded<V: Encodable>(_ value: V) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
}
