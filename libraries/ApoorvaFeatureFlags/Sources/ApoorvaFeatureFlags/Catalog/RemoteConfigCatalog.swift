//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum RemoteConfigValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}

/// One app-level Remote Config parameter — a group whose value is a typed, `Decodable` config
/// object (e.g. `FeatureFlags.billing`), or a flat scalar (e.g.
/// `FeatureFlags.minAppVersion`). There is no per-field flag — `billing` is the only flag;
/// `BillingConfig` just happens to carry several properties. App-level only: org/store/role
/// permissioning is a separate concern (a permission matrix), not handled here. Create the matching
/// parameter in the Firebase console with this `key` after adding it here; `defaultValue` keeps the
/// app safe before the console parameter exists or has been fetched. `Value: Decodable` so
/// `AppConfig.object(_:)` can decode it straight off `JSONDecoder`. Object configs additionally
/// conform to `FeatureFlagDefaultValue` so their `defaultValue` doesn't need to be passed in by
/// hand; the two scalar flags don't, and keep the explicit-`defaultValue` initializer.
public struct FeatureFlag<Value: Decodable & Sendable>: Sendable {
    public let key: String
    public let title: String
    public let kind: RemoteConfigValueKind
    public let defaultValue: Value

    public init(key: String, title: String, kind: RemoteConfigValueKind, defaultValue: Value) {
        self.key = key
        self.title = title
        self.kind = kind
        self.defaultValue = defaultValue
    }
}

extension FeatureFlag: Equatable {
    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
}

extension FeatureFlag: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

/// A group config's own compiled-in fallback (e.g. `AuthConfig.defaultValue`). Only object
/// configs conform — each is a type built for exactly one flag, so its default is unambiguous. The
/// two scalar flags (`String`, `Double`) deliberately don't: their defaults are flag-specific, not
/// type-specific, so they keep passing `defaultValue:` explicitly. Named distinctly from
/// `RemoteConfigDefaultValue` (`RemoteConfigServicing.swift`) — that one is the raw bool/string/
/// number/json value a `RemoteConfigServicing` conformer hands back; this one is a typed config's
/// own default.
public protocol FeatureFlagDefaultValue {
    static var defaultValue: Self { get }
}

public extension FeatureFlag where Value: FeatureFlagDefaultValue {
    init(key: String, title: String, kind: RemoteConfigValueKind) {
        self.init(key: key, title: title, kind: kind, defaultValue: Value.defaultValue)
    }
}

/// Every Remote Config parameter's literal key, kept separate from the flag declarations below so
/// the console parameter name is defined exactly once, independent of how it's consumed.
public enum RemoteConfigKey: String {
    case auth, billing, printing, inventory, insights, staff, offers, summary, plan, kill, orders, suppliers, expenses
    case minAppVersion = "min_app_version"
    case syncIntervalSec = "sync.interval_sec"
}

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

/// A plain, non-generic listing of every Remote Config parameter — for Developer Settings and
/// compiled-defaults purposes only. Intentionally not derived from `FeatureFlag<Value>` generically
/// (that would need type erasure across groups/scalars); each entry's `key`/`title`/`kind` is just
/// duplicated by hand to keep this list and the real work it does (parse JSON text, prune stale
/// override keys) simple and concrete. Add a line here alongside any new `FeatureFlag` case.
public enum RemoteConfigCatalog {
    public struct Entry: Sendable {
        public let key: String
        public let title: String
        public let kind: RemoteConfigValueKind
    }

    public static let entries: [Entry] = [
        Entry(key: "auth", title: "Auth", kind: .object),
        Entry(key: "billing", title: "Billing", kind: .object),
        Entry(key: "printing", title: "Printing", kind: .object),
        Entry(key: "inventory", title: "Inventory", kind: .object),
        Entry(key: "insights", title: "Insights", kind: .object),
        Entry(key: "staff", title: "Staff", kind: .object),
        Entry(key: "offers", title: "Offers", kind: .object),
        Entry(key: "summary", title: "Summary", kind: .object),
        Entry(key: "plan", title: "Plan", kind: .object),
        Entry(key: "kill", title: "Kill", kind: .object),
        Entry(key: "orders", title: "Orders", kind: .object),
        Entry(key: "suppliers", title: "Suppliers", kind: .object),
        Entry(key: "expenses", title: "Expenses", kind: .object),
        Entry(key: "min_app_version", title: "Min App Version", kind: .string),
        Entry(key: "sync.interval_sec", title: "Sync Interval Sec", kind: .number)
    ]
}
