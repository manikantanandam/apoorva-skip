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
            FeatureFlag<AuthConfig>.auth.key: .json(encoded(AuthConfig.compiledDefault)),
            FeatureFlag<BillingConfig>.billing.key: .json(encoded(BillingConfig.compiledDefault)),
            FeatureFlag<PrintingConfig>.printing.key: .json(encoded(PrintingConfig.compiledDefault)),
            FeatureFlag<InventoryConfig>.inventory.key: .json(encoded(InventoryConfig.compiledDefault)),
            FeatureFlag<InsightsConfig>.insights.key: .json(encoded(InsightsConfig.compiledDefault)),
            FeatureFlag<StaffConfig>.staff.key: .json(encoded(StaffConfig.compiledDefault)),
            FeatureFlag<OffersConfig>.offers.key: .json(encoded(OffersConfig.compiledDefault)),
            FeatureFlag<SummaryConfig>.summary.key: .json(encoded(SummaryConfig.compiledDefault)),
            FeatureFlag<PlanConfig>.plan.key: .json(encoded(PlanConfig.compiledDefault)),
            FeatureFlag<KillConfig>.kill.key: .json(encoded(KillConfig.compiledDefault)),
            FeatureFlag<OrdersConfig>.orders.key: .json(encoded(OrdersConfig.compiledDefault)),
            FeatureFlag<SuppliersConfig>.suppliers.key: .json(encoded(SuppliersConfig.compiledDefault)),
            FeatureFlag<ExpensesConfig>.expenses.key: .json(encoded(ExpensesConfig.compiledDefault)),
            FeatureFlag<String>.minAppVersion.key: .string(FeatureFlag<String>.minAppVersion.defaultValue),
            FeatureFlag<Double>.syncIntervalSec.key: .number(FeatureFlag<Double>.syncIntervalSec.defaultValue)
        ]
    }

    private static func encoded<V: Encodable>(_ value: V) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }
}
