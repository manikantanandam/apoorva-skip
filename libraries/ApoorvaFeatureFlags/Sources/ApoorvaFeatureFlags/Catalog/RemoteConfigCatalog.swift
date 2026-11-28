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
/// `AppConfig.object(_:)` can decode it straight off `JSONDecoder` — no bespoke protocol needed.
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

/// Every Remote Config flag, declared once each as an explicitly-typed static constant — the single
/// place to add a new flag. Callers reference these by qualified name (e.g. `FeatureFlags.billing`);
/// see `docs/decisions/remote-config.md` for why this replaced one `FeatureFlag where Value == X`
/// extension per flag.
public enum FeatureFlags {
    public static let auth = FeatureFlag<AuthConfig>(key: "auth", title: "Auth", kind: .object, defaultValue: .compiledDefault)
    public static let billing = FeatureFlag<BillingConfig>(key: "billing", title: "Billing", kind: .object, defaultValue: .compiledDefault)
    public static let printing = FeatureFlag<PrintingConfig>(key: "printing", title: "Printing", kind: .object, defaultValue: .compiledDefault)
    public static let inventory = FeatureFlag<InventoryConfig>(key: "inventory", title: "Inventory", kind: .object, defaultValue: .compiledDefault)
    public static let insights = FeatureFlag<InsightsConfig>(key: "insights", title: "Insights", kind: .object, defaultValue: .compiledDefault)
    public static let staff = FeatureFlag<StaffConfig>(key: "staff", title: "Staff", kind: .object, defaultValue: .compiledDefault)
    public static let offers = FeatureFlag<OffersConfig>(key: "offers", title: "Offers", kind: .object, defaultValue: .compiledDefault)
    public static let summary = FeatureFlag<SummaryConfig>(key: "summary", title: "Summary", kind: .object, defaultValue: .compiledDefault)
    public static let plan = FeatureFlag<PlanConfig>(key: "plan", title: "Plan", kind: .object, defaultValue: .compiledDefault)
    public static let kill = FeatureFlag<KillConfig>(key: "kill", title: "Kill", kind: .object, defaultValue: .compiledDefault)
    public static let orders = FeatureFlag<OrdersConfig>(key: "orders", title: "Orders", kind: .object, defaultValue: .compiledDefault)
    public static let suppliers = FeatureFlag<SuppliersConfig>(key: "suppliers", title: "Suppliers", kind: .object, defaultValue: .compiledDefault)
    public static let expenses = FeatureFlag<ExpensesConfig>(key: "expenses", title: "Expenses", kind: .object, defaultValue: .compiledDefault)
    public static let minAppVersion = FeatureFlag<String>(key: "min_app_version", title: "Min App Version", kind: .string, defaultValue: "1.0.0")
    public static let syncIntervalSec = FeatureFlag<Double>(key: "sync.interval_sec", title: "Sync Interval Sec", kind: .number, defaultValue: 30)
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
