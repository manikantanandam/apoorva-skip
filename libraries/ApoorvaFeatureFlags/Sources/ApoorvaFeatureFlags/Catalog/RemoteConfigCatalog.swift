//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum RemoteConfigValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}

/// One app-level Remote Config parameter — a group whose value is a typed, `Decodable` config
/// object (e.g. `FeatureFlag<BillingConfig>.billing`), or a flat scalar (e.g.
/// `FeatureFlag<String>.minAppVersion`). There is no per-field flag — `billing` is the only flag;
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

public extension FeatureFlag where Value == AuthConfig {
    static let auth = FeatureFlag(key: "auth", title: "Auth", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == BillingConfig {
    static let billing = FeatureFlag(key: "billing", title: "Billing", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == PrintingConfig {
    static let printing = FeatureFlag(key: "printing", title: "Printing", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == InventoryConfig {
    static let inventory = FeatureFlag(key: "inventory", title: "Inventory", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == InsightsConfig {
    static let insights = FeatureFlag(key: "insights", title: "Insights", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == StaffConfig {
    static let staff = FeatureFlag(key: "staff", title: "Staff", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == OffersConfig {
    static let offers = FeatureFlag(key: "offers", title: "Offers", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == SummaryConfig {
    static let summary = FeatureFlag(key: "summary", title: "Summary", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == PlanConfig {
    static let plan = FeatureFlag(key: "plan", title: "Plan", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == KillConfig {
    static let kill = FeatureFlag(key: "kill", title: "Kill", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == OrdersConfig {
    static let orders = FeatureFlag(key: "orders", title: "Orders", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == SuppliersConfig {
    static let suppliers = FeatureFlag(key: "suppliers", title: "Suppliers", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == ExpensesConfig {
    static let expenses = FeatureFlag(key: "expenses", title: "Expenses", kind: .object, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == String {
    static let minAppVersion = FeatureFlag(key: "min_app_version", title: "Min App Version", kind: .string, defaultValue: "1.0.0")
}

public extension FeatureFlag where Value == Double {
    static let syncIntervalSec = FeatureFlag(key: "sync.interval_sec", title: "Sync Interval Sec", kind: .number, defaultValue: 30)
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
