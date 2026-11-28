//
//  FeatureFlags.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config flag, declared once each as an explicitly-typed static constant — the single
/// place to add a new flag. Callers reference these by qualified name (e.g. `FeatureFlags.billing`);
/// see `docs/decisions/remote-config.md` for why this replaced one `FeatureFlag where Value == X`
/// extension per flag.
public enum FeatureFlags {
    public static let auth = FeatureFlag<AuthConfig>(key: RemoteConfigKey.auth.rawValue, title: "Auth", kind: .object)
    public static let billing = FeatureFlag<BillingConfig>(key: RemoteConfigKey.billing.rawValue, title: "Billing", kind: .object)
    public static let printing = FeatureFlag<PrintingConfig>(key: RemoteConfigKey.printing.rawValue, title: "Printing", kind: .object)
    public static let inventory = FeatureFlag<InventoryConfig>(key: RemoteConfigKey.inventory.rawValue, title: "Inventory", kind: .object)
    public static let insights = FeatureFlag<InsightsConfig>(key: RemoteConfigKey.insights.rawValue, title: "Insights", kind: .object)
    public static let staff = FeatureFlag<StaffConfig>(key: RemoteConfigKey.staff.rawValue, title: "Staff", kind: .object)
    public static let offers = FeatureFlag<OffersConfig>(key: RemoteConfigKey.offers.rawValue, title: "Offers", kind: .object)
    public static let summary = FeatureFlag<SummaryConfig>(key: RemoteConfigKey.summary.rawValue, title: "Summary", kind: .object)
    public static let plan = FeatureFlag<PlanConfig>(key: RemoteConfigKey.plan.rawValue, title: "Plan", kind: .object)
    public static let kill = FeatureFlag<KillConfig>(key: RemoteConfigKey.kill.rawValue, title: "Kill", kind: .object)
    public static let orders = FeatureFlag<OrdersConfig>(key: RemoteConfigKey.orders.rawValue, title: "Orders", kind: .object)
    public static let suppliers = FeatureFlag<SuppliersConfig>(key: RemoteConfigKey.suppliers.rawValue, title: "Suppliers", kind: .object)
    public static let expenses = FeatureFlag<ExpensesConfig>(key: RemoteConfigKey.expenses.rawValue, title: "Expenses", kind: .object)
    public static let minAppVersion = FeatureFlag<String>(key: RemoteConfigKey.minAppVersion.rawValue, title: "Min App Version", kind: .string, defaultValue: "1.0.0")
    public static let syncIntervalSec = FeatureFlag<Double>(key: RemoteConfigKey.syncIntervalSec.rawValue, title: "Sync Interval Sec", kind: .number, defaultValue: 30)
}
