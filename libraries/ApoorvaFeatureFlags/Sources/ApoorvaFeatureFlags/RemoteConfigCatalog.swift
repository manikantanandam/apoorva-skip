//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum RemoteConfigValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}

/// A single Remote Config value, closed and `Sendable` so the catalogue never leaks `Any` or a
/// concrete provider's SDK types.
public enum RemoteConfigValue: Sendable {
    case bool(Bool)
    case string(String)
    case number(Double)
    case objectJSON(Data)

    var asDefaultValue: RemoteConfigDefaultValue {
        switch self {
        case .bool(let value): return .bool(value)
        case .string(let value): return .string(value)
        case .number(let value): return .number(value)
        case .objectJSON(let data): return .json(data)
        }
    }
}

/// Any type a `FeatureFlag` can hold as its value — knows only how to describe itself as a
/// `RemoteConfigValue`, so `FeatureFlag<Value>` never needs a runtime kind switch to encode its
/// compiled default.
public protocol RemoteConfigFlagValue: Sendable {
    func asRemoteConfigValue() -> RemoteConfigValue
}

extension Bool: RemoteConfigFlagValue {
    public func asRemoteConfigValue() -> RemoteConfigValue { .bool(self) }
}

extension String: RemoteConfigFlagValue {
    public func asRemoteConfigValue() -> RemoteConfigValue { .string(self) }
}

extension Double: RemoteConfigFlagValue {
    public func asRemoteConfigValue() -> RemoteConfigValue { .number(self) }
}

/// Type-erased view of a `FeatureFlag<Value>`, for code that needs to iterate the whole catalogue
/// across different `Value` types (sync, defaults, Developer Settings).
public protocol AnyFeatureFlag: Sendable {
    var key: String { get }
    var title: String { get }
    var kind: RemoteConfigValueKind { get }
    var isAppOnly: Bool { get }
    /// Non-empty only for an object-kind flag (a group) — its bool leaf fields.
    var objectLeafFields: [FeatureFlag<Bool>] { get }
    var compiledValue: RemoteConfigValue { get }
}

/// One Remote Config parameter, or one bool field inside another flag's group object. Both are the
/// same type — a group is `FeatureFlag<SomeGroupStruct>` (e.g. `FeatureFlag<BillingFlags>.billing`),
/// a leaf is `FeatureFlag<Bool>` (e.g. `FeatureFlag<Bool>.creditSales`) carrying its own `groupKey`/
/// `jsonFieldName` so it needs nothing else to resolve or display itself. Create the matching
/// parameter in the Firebase console with a group's `key` after adding it here; the compiled default
/// keeps the app safe before the console parameter exists or has been fetched.
public struct FeatureFlag<Value: RemoteConfigFlagValue>: AnyFeatureFlag {
    public let key: String
    public let title: String
    public let kind: RemoteConfigValueKind
    /// App-level only: orgs/stores/roles can't change this flag at all.
    public let isAppOnly: Bool
    public let defaultValue: Value
    /// Set only when this flag is itself a bool leaf field inside another flag's group object
    /// (e.g. `"billing"` for `FeatureFlag<Bool>.creditSales`) — `nil` for a group or a scalar.
    public let groupKey: String?
    /// This leaf's field name inside its group's JSON object (e.g. `"credit_sales"`) — `nil` unless `groupKey` is set.
    public let jsonFieldName: String?
    public let objectLeafFields: [FeatureFlag<Bool>]

    public var compiledValue: RemoteConfigValue { defaultValue.asRemoteConfigValue() }

    public init(key: String, title: String, kind: RemoteConfigValueKind, isAppOnly: Bool, defaultValue: Value,
                groupKey: String? = nil, jsonFieldName: String? = nil, objectLeafFields: [FeatureFlag<Bool>] = []) {
        self.key = key
        self.title = title
        self.kind = kind
        self.isAppOnly = isAppOnly
        self.defaultValue = defaultValue
        self.groupKey = groupKey
        self.jsonFieldName = jsonFieldName
        self.objectLeafFields = objectLeafFields
    }
}

extension FeatureFlag: Equatable {
    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
}

extension FeatureFlag: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

public extension FeatureFlag where Value == AuthFlags {
    static let auth = FeatureFlag(key: "auth", title: "Auth", kind: .object, isAppOnly: true,
        defaultValue: AuthFlags.compiledDefault, objectLeafFields: AuthFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == BillingFlags {
    static let billing = FeatureFlag(key: "billing", title: "Billing", kind: .object, isAppOnly: false,
        defaultValue: BillingFlags.compiledDefault, objectLeafFields: BillingFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == PrintingFlags {
    static let printing = FeatureFlag(key: "printing", title: "Printing", kind: .object, isAppOnly: false,
        defaultValue: PrintingFlags.compiledDefault, objectLeafFields: PrintingFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == InventoryFlags {
    static let inventory = FeatureFlag(key: "inventory", title: "Inventory", kind: .object, isAppOnly: false,
        defaultValue: InventoryFlags.compiledDefault, objectLeafFields: InventoryFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == InsightsFlags {
    static let insights = FeatureFlag(key: "insights", title: "Insights", kind: .object, isAppOnly: false,
        defaultValue: InsightsFlags.compiledDefault, objectLeafFields: InsightsFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == StaffFlags {
    static let staff = FeatureFlag(key: "staff", title: "Staff", kind: .object, isAppOnly: false,
        defaultValue: StaffFlags.compiledDefault, objectLeafFields: StaffFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == OffersFlags {
    static let offers = FeatureFlag(key: "offers", title: "Offers", kind: .object, isAppOnly: false,
        defaultValue: OffersFlags.compiledDefault, objectLeafFields: OffersFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == SummaryFlags {
    static let summary = FeatureFlag(key: "summary", title: "Summary", kind: .object, isAppOnly: false,
        defaultValue: SummaryFlags.compiledDefault, objectLeafFields: SummaryFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == PlanFlags {
    static let plan = FeatureFlag(key: "plan", title: "Plan", kind: .object, isAppOnly: false,
        defaultValue: PlanFlags.compiledDefault, objectLeafFields: PlanFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == KillFlags {
    static let kill = FeatureFlag(key: "kill", title: "Kill", kind: .object, isAppOnly: true,
        defaultValue: KillFlags.compiledDefault, objectLeafFields: KillFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == OrdersFlags {
    static let orders = FeatureFlag(key: "orders", title: "Orders", kind: .object, isAppOnly: false,
        defaultValue: OrdersFlags.compiledDefault, objectLeafFields: OrdersFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == SuppliersFlags {
    static let suppliers = FeatureFlag(key: "suppliers", title: "Suppliers", kind: .object, isAppOnly: false,
        defaultValue: SuppliersFlags.compiledDefault, objectLeafFields: SuppliersFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == ExpensesFlags {
    static let expenses = FeatureFlag(key: "expenses", title: "Expenses", kind: .object, isAppOnly: false,
        defaultValue: ExpensesFlags.compiledDefault, objectLeafFields: ExpensesFlags.leafFields.map(\.field))
}

public extension FeatureFlag where Value == String {
    static let minAppVersion = FeatureFlag(key: "min_app_version", title: "Min App Version", kind: .string,
        isAppOnly: true, defaultValue: "1.0.0")
}

public extension FeatureFlag where Value == Double {
    static let syncIntervalSec = FeatureFlag(key: "sync.interval_sec", title: "Sync Interval Sec", kind: .number,
        isAppOnly: true, defaultValue: 30)
}

/// The whole Remote Config catalogue, type-erased so groups and scalars (different `Value` types)
/// can sit in one list.
public enum RemoteConfigCatalog {
    public static let allGroups: [any AnyFeatureFlag] = [
        FeatureFlag<AuthFlags>.auth, FeatureFlag<BillingFlags>.billing, FeatureFlag<PrintingFlags>.printing,
        FeatureFlag<InventoryFlags>.inventory, FeatureFlag<InsightsFlags>.insights, FeatureFlag<StaffFlags>.staff,
        FeatureFlag<OffersFlags>.offers, FeatureFlag<SummaryFlags>.summary, FeatureFlag<PlanFlags>.plan,
        FeatureFlag<KillFlags>.kill, FeatureFlag<OrdersFlags>.orders, FeatureFlag<SuppliersFlags>.suppliers,
        FeatureFlag<ExpensesFlags>.expenses, FeatureFlag<String>.minAppVersion, FeatureFlag<Double>.syncIntervalSec
    ]
    public static let allLeaves: [FeatureFlag<Bool>] = allGroups.flatMap(\.objectLeafFields)
}
