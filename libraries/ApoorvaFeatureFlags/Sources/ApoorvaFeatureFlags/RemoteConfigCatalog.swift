//
//  RemoteConfigCatalog.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum RemoteConfigValueKind: String, Sendable, CaseIterable {
    case bool, string, number, object
}

/// A single Remote Config value, closed and `Sendable` so the catalogue never leaks `Any` or a
/// concrete provider's SDK types. `.objectJSON` carries the pre-encoded compiled default for an
/// object-kind flag — decoding into the concrete `RemoteConfigObjectValue` type happens where the
/// type is statically known (`AppConfig.object(_:as:)`), never here.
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

/// One Remote Config parameter: a group (`auth`, `billing`, ...), whose decoded value is a typed,
/// `Decodable` object, or a flat scalar (`min_app_version`, `sync.interval_sec`). This is the
/// single source of truth for the Firebase console parameter list — create each parameter with
/// this same `key`. Create the matching parameter in the Firebase console after adding a case here;
/// the compiled default keeps the app safe before the console parameter exists or has been fetched.
public struct FeatureFlag: Sendable, Hashable {
    public let key: String
    public let title: String
    public let kind: RemoteConfigValueKind
    /// App-level only: orgs/stores/roles can't change this flag at all. True for `auth`/`kill`
    /// (security- and ops-sensitive) and for the two scalar flags (their layering is per-flag, not
    /// per-field, and neither has ever been org/store/role-overridable).
    public let isAppOnly: Bool
    /// Only non-empty for `.object` kind — every bool leaf field this group's value carries.
    public let objectLeafFields: [FeatureFlagLeafField]

    private let defaultBool: Bool
    private let defaultString: String
    private let defaultNumber: Double
    private let defaultObjectJSON: Data?

    public static func == (lhs: FeatureFlag, rhs: FeatureFlag) -> Bool { lhs.key == rhs.key }
    public func hash(into hasher: inout Hasher) { hasher.combine(key) }

    /// The compiled default value, typed by `kind`.
    public var value: RemoteConfigValue {
        switch kind {
        case .bool: return .bool(defaultBool)
        case .string: return .string(defaultString)
        case .number: return .number(defaultNumber)
        case .object: return .objectJSON(defaultObjectJSON ?? Data())
        }
    }

    private init(key: String, title: String, kind: RemoteConfigValueKind, isAppOnly: Bool,
                 defaultBool: Bool = false, defaultString: String = "", defaultNumber: Double = 0,
                 defaultObjectJSON: Data? = nil, objectLeafFields: [FeatureFlagLeafField] = []) {
        self.key = key
        self.title = title
        self.kind = kind
        self.isAppOnly = isAppOnly
        self.defaultBool = defaultBool
        self.defaultString = defaultString
        self.defaultNumber = defaultNumber
        self.defaultObjectJSON = defaultObjectJSON
        self.objectLeafFields = objectLeafFields
    }

    private static func object<V: RemoteConfigObjectValue>(key: String, title: String, isAppOnly: Bool,
                                                            type: V.Type) -> FeatureFlag {
        FeatureFlag(key: key, title: title, kind: .object, isAppOnly: isAppOnly,
                    defaultObjectJSON: try? JSONEncoder().encode(V.compiledDefault),
                    objectLeafFields: V.leafFields.map(\.field))
    }

    public static let auth = object(key: "auth", title: "Auth", isAppOnly: true, type: AuthFlags.self)
    public static let billing = object(key: "billing", title: "Billing", isAppOnly: false, type: BillingFlags.self)
    public static let printing = object(key: "printing", title: "Printing", isAppOnly: false, type: PrintingFlags.self)
    public static let inventory = object(key: "inventory", title: "Inventory", isAppOnly: false, type: InventoryFlags.self)
    public static let insights = object(key: "insights", title: "Insights", isAppOnly: false, type: InsightsFlags.self)
    public static let staff = object(key: "staff", title: "Staff", isAppOnly: false, type: StaffFlags.self)
    public static let offers = object(key: "offers", title: "Offers", isAppOnly: false, type: OffersFlags.self)
    public static let summary = object(key: "summary", title: "Summary", isAppOnly: false, type: SummaryFlags.self)
    public static let plan = object(key: "plan", title: "Plan", isAppOnly: false, type: PlanFlags.self)
    public static let kill = object(key: "kill", title: "Kill", isAppOnly: true, type: KillFlags.self)
    public static let orders = object(key: "orders", title: "Orders", isAppOnly: false, type: OrdersFlags.self)
    public static let suppliers = object(key: "suppliers", title: "Suppliers", isAppOnly: false, type: SuppliersFlags.self)
    public static let expenses = object(key: "expenses", title: "Expenses", isAppOnly: false, type: ExpensesFlags.self)

    public static let minAppVersion = FeatureFlag(key: "min_app_version", title: "Min App Version",
                                                  kind: .string, isAppOnly: true, defaultString: "1.0.0")
    public static let syncIntervalSec = FeatureFlag(key: "sync.interval_sec", title: "Sync Interval Sec",
                                                     kind: .number, isAppOnly: true, defaultNumber: 30)

    public static let allCases: [FeatureFlag] = [
        .auth, .billing, .printing, .inventory, .insights, .staff, .offers, .summary, .plan, .kill,
        .orders, .suppliers, .expenses, .minAppVersion, .syncIntervalSec
    ]
}
