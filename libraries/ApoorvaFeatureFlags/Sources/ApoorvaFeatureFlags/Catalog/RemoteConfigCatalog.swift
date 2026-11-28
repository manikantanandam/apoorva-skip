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
    var compiledValue: RemoteConfigValue { get }
    /// The live Remote Config value (falling back to the compiled default), for display/sync.
    func liveValue(from service: RemoteConfigServicing) -> RemoteConfigValue
}

/// One Remote Config parameter — a group whose value is a typed, `Decodable` config object (e.g.
/// `FeatureFlag<BillingConfig>.billing`), or a flat scalar (e.g. `FeatureFlag<String>.minAppVersion`).
/// There is no separate per-field "flag" — `billing` is the only flag; `BillingConfig` just happens
/// to carry several bool properties. Create the matching parameter in the Firebase console with this
/// `key` after adding it here; the compiled default keeps the app safe before the console parameter
/// exists or has been fetched.
public struct FeatureFlag<Value: RemoteConfigFlagValue>: AnyFeatureFlag {
    public let key: String
    public let title: String
    public let kind: RemoteConfigValueKind
    /// App-level only: orgs/stores/roles can't override this flag's fields at all.
    public let isAppOnly: Bool
    public let defaultValue: Value

    public var compiledValue: RemoteConfigValue { defaultValue.asRemoteConfigValue() }

    public init(key: String, title: String, kind: RemoteConfigValueKind, isAppOnly: Bool, defaultValue: Value) {
        self.key = key
        self.title = title
        self.kind = kind
        self.isAppOnly = isAppOnly
        self.defaultValue = defaultValue
    }
}

extension FeatureFlag: Equatable {
    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
}

extension FeatureFlag: Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

public extension FeatureFlag where Value == String {
    func liveValue(from service: RemoteConfigServicing) -> RemoteConfigValue {
        .string(service.stringValue(forKey: key) ?? defaultValue)
    }
}

public extension FeatureFlag where Value == Double {
    func liveValue(from service: RemoteConfigServicing) -> RemoteConfigValue {
        .number(service.numberValue(forKey: key) ?? defaultValue)
    }
}

public extension FeatureFlag where Value: RemoteConfigObjectValue {
    func liveValue(from service: RemoteConfigServicing) -> RemoteConfigValue {
        let resolved = service.jsonValue(forKey: key, as: Value.self) ?? defaultValue
        return .objectJSON((try? JSONEncoder().encode(resolved)) ?? Data())
    }
}

public extension FeatureFlag where Value == AuthConfig {
    static let auth = FeatureFlag(key: "auth", title: "Auth", kind: .object, isAppOnly: true, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == BillingConfig {
    static let billing = FeatureFlag(key: "billing", title: "Billing", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == PrintingConfig {
    static let printing = FeatureFlag(key: "printing", title: "Printing", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == InventoryConfig {
    static let inventory = FeatureFlag(key: "inventory", title: "Inventory", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == InsightsConfig {
    static let insights = FeatureFlag(key: "insights", title: "Insights", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == StaffConfig {
    static let staff = FeatureFlag(key: "staff", title: "Staff", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == OffersConfig {
    static let offers = FeatureFlag(key: "offers", title: "Offers", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == SummaryConfig {
    static let summary = FeatureFlag(key: "summary", title: "Summary", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == PlanConfig {
    static let plan = FeatureFlag(key: "plan", title: "Plan", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == KillConfig {
    static let kill = FeatureFlag(key: "kill", title: "Kill", kind: .object, isAppOnly: true, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == OrdersConfig {
    static let orders = FeatureFlag(key: "orders", title: "Orders", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == SuppliersConfig {
    static let suppliers = FeatureFlag(key: "suppliers", title: "Suppliers", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
}

public extension FeatureFlag where Value == ExpensesConfig {
    static let expenses = FeatureFlag(key: "expenses", title: "Expenses", kind: .object, isAppOnly: false, defaultValue: .compiledDefault)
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
/// can sit in one list. Every flag here is a peer — there is no separate per-field catalogue.
public enum RemoteConfigCatalog {
    public static let allGroups: [any AnyFeatureFlag] = [
        FeatureFlag<AuthConfig>.auth, FeatureFlag<BillingConfig>.billing, FeatureFlag<PrintingConfig>.printing,
        FeatureFlag<InventoryConfig>.inventory, FeatureFlag<InsightsConfig>.insights, FeatureFlag<StaffConfig>.staff,
        FeatureFlag<OffersConfig>.offers, FeatureFlag<SummaryConfig>.summary, FeatureFlag<PlanConfig>.plan,
        FeatureFlag<KillConfig>.kill, FeatureFlag<OrdersConfig>.orders, FeatureFlag<SuppliersConfig>.suppliers,
        FeatureFlag<ExpensesConfig>.expenses, FeatureFlag<String>.minAppVersion, FeatureFlag<Double>.syncIntervalSec
    ]
}
