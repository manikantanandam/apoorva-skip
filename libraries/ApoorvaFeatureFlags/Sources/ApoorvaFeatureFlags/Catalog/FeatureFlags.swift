//
//  FeatureFlags.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config flag, declared once each as an explicitly-typed static constant — the single
/// place to add a new flag. Callers reference these by qualified name (e.g. `FeatureFlags.billing`);
/// see `docs/decisions/remote-config.md` for why this replaced one `FeatureFlag where Value == X`
/// extension per flag.
enum FeatureFlags {
    static let auth = FeatureFlag<AuthConfig>(key: FeatureFlagKey.auth.rawValue, title: "Auth", kind: .object)
    static let billing = FeatureFlag<BillingConfig>(key: FeatureFlagKey.billing.rawValue, title: "Billing", kind: .object)
    static let printing = FeatureFlag<PrintingConfig>(key: FeatureFlagKey.printing.rawValue, title: "Printing", kind: .object)
    static let inventory = FeatureFlag<InventoryConfig>(key: FeatureFlagKey.inventory.rawValue, title: "Inventory", kind: .object)
    static let insights = FeatureFlag<InsightsConfig>(key: FeatureFlagKey.insights.rawValue, title: "Insights", kind: .object)
    static let staff = FeatureFlag<StaffConfig>(key: FeatureFlagKey.staff.rawValue, title: "Staff", kind: .object)
    static let offers = FeatureFlag<OffersConfig>(key: FeatureFlagKey.offers.rawValue, title: "Offers", kind: .object)
    static let summary = FeatureFlag<SummaryConfig>(key: FeatureFlagKey.summary.rawValue, title: "Summary", kind: .object)
    static let plan = FeatureFlag<PlanConfig>(key: FeatureFlagKey.plan.rawValue, title: "Plan", kind: .object)
    static let kill = FeatureFlag<KillConfig>(key: FeatureFlagKey.kill.rawValue, title: "Kill", kind: .object)
    static let orders = FeatureFlag<OrdersConfig>(key: FeatureFlagKey.orders.rawValue, title: "Orders", kind: .object)
    static let suppliers = FeatureFlag<SuppliersConfig>(key: FeatureFlagKey.suppliers.rawValue, title: "Suppliers", kind: .object)
    static let expenses = FeatureFlag<ExpensesConfig>(key: FeatureFlagKey.expenses.rawValue, title: "Expenses", kind: .object)
    static let notifications = FeatureFlag<NotificationsConfig>(key: FeatureFlagKey.notifications.rawValue, title: "Notifications", kind: .object)
    static let signedInDevices = FeatureFlag<SignedInDevicesConfig>(key: FeatureFlagKey.signedInDevices.rawValue, title: "Signed-in Devices", kind: .object)
    static let language = FeatureFlag<LanguageConfig>(key: FeatureFlagKey.language.rawValue, title: "Language", kind: .object)
    static let signInMethods = FeatureFlag<SignInMethodsConfig>(key: FeatureFlagKey.signInMethods.rawValue, title: "Sign-in Methods", kind: .object)
    static let receipts = FeatureFlag<ReceiptsConfig>(key: FeatureFlagKey.receipts.rawValue, title: "Receipts", kind: .object)
    static let tax = FeatureFlag<TaxConfig>(key: FeatureFlagKey.tax.rawValue, title: "Tax", kind: .object)
    static let payments = FeatureFlag<PaymentsConfig>(key: FeatureFlagKey.payments.rawValue, title: "Payments", kind: .object)
    static let backup = FeatureFlag<BackupConfig>(key: FeatureFlagKey.backup.rawValue, title: "Backup", kind: .object)
    static let admin = FeatureFlag<AdminConfig>(key: FeatureFlagKey.admin.rawValue, title: "Admin", kind: .object)
    static let customer = FeatureFlag<CustomerConfig>(key: FeatureFlagKey.customer.rawValue, title: "Customer", kind: .object)
    static let cashflow = FeatureFlag<CashflowConfig>(key: FeatureFlagKey.cashflow.rawValue, title: "Cashflow", kind: .object)
    static let invitations = FeatureFlag<InvitationsConfig>(key: FeatureFlagKey.invitations.rawValue, title: "Invitations", kind: .object)
    static let help = FeatureFlag<HelpConfig>(key: FeatureFlagKey.help.rawValue, title: "Help", kind: .object)
    static let design = FeatureFlag<DesignConfig>(key: FeatureFlagKey.design.rawValue, title: "Design", kind: .object)
    static let inAppPurchases = FeatureFlag<InAppPurchasesConfig>(key: FeatureFlagKey.inAppPurchases.rawValue, title: "In-app Purchases", kind: .object)
    static let minAppVersion = FeatureFlag<String>(key: FeatureFlagKey.minAppVersion.rawValue, title: "Min App Version", kind: .string, defaultValue: "1.0.0")
    static let syncIntervalSec = FeatureFlag<Double>(key: FeatureFlagKey.syncIntervalSec.rawValue, title: "Sync Interval Sec", kind: .number, defaultValue: 30)
}
