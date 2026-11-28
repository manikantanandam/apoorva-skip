//
//  RemoteConfigGroupValues.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A Remote Config group's decoded JSON object (e.g. `billing` → `{"credit_sales": true, ...}`).
/// Each conforming type pairs its properties with the matching `FeatureFlag<Bool>` leaf (declared
/// once in `FeatureFlags.swift`) via a `WritableKeyPath` — no field name is ever derived by slicing
/// a key string at runtime.
public protocol RemoteConfigObjectValue: RemoteConfigFlagValue, Codable, Sendable, Equatable {
    static var leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<Self, Bool>)] { get }
    static var compiledDefault: Self { get }
}

public extension RemoteConfigObjectValue {
    func asRemoteConfigValue() -> RemoteConfigValue {
        .objectJSON((try? JSONEncoder().encode(self)) ?? Data())
    }
}

public struct AuthFlags: RemoteConfigObjectValue {
    public var phoneOTP: Bool
    public var emailPassword: Bool
    public var google: Bool
    public var apple: Bool
    public var emailVerificationRequired: Bool
    public var registrationsOpen: Bool

    enum CodingKeys: String, CodingKey {
        case phoneOTP = "phone_otp"
        case emailPassword = "email_password"
        case google
        case apple
        case emailVerificationRequired = "email_verification_required"
        case registrationsOpen = "registrations_open"
    }

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<AuthFlags, Bool>)] = [
        (.authPhoneOTP, \.phoneOTP), (.authEmailPassword, \.emailPassword), (.authGoogle, \.google),
        (.authApple, \.apple), (.authEmailVerificationRequired, \.emailVerificationRequired),
        (.authRegistrationsOpen, \.registrationsOpen)
    ]

    public static let compiledDefault = AuthFlags(phoneOTP: false, emailPassword: true, google: false,
                                                   apple: false, emailVerificationRequired: true, registrationsOpen: true)
}

public struct BillingFlags: RemoteConfigObjectValue {
    public var creditSales: Bool
    public var returns: Bool
    public var holdBills: Bool
    public var splitPayment: Bool
    public var staffCommission: Bool
    public var calculatorMode: Bool
    public var wholesalePrice: Bool
    public var warranty: Bool

    enum CodingKeys: String, CodingKey {
        case creditSales = "credit_sales"
        case returns
        case holdBills = "hold_bills"
        case splitPayment = "split_payment"
        case staffCommission = "staff_commission"
        case calculatorMode = "calculator_mode"
        case wholesalePrice = "wholesale_price"
        case warranty
    }

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<BillingFlags, Bool>)] = [
        (.creditSales, \.creditSales), (.returns, \.returns), (.holdBills, \.holdBills),
        (.splitPayment, \.splitPayment), (.staffCommission, \.staffCommission),
        (.calculatorMode, \.calculatorMode), (.wholesalePrice, \.wholesalePrice), (.warranty, \.warranty)
    ]

    public static let compiledDefault = BillingFlags(creditSales: true, returns: true, holdBills: true,
                                                      splitPayment: true, staffCommission: true,
                                                      calculatorMode: true, wholesalePrice: true, warranty: false)
}

public struct PrintingFlags: RemoteConfigObjectValue {
    public var bluetooth: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<PrintingFlags, Bool>)] = [
        (.bluetoothPrinting, \.bluetooth)
    ]
    public static let compiledDefault = PrintingFlags(bluetooth: false)
}

public struct InventoryFlags: RemoteConfigObjectValue {
    public var edit: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<InventoryFlags, Bool>)] = [
        (.inventoryEdit, \.edit)
    ]
    public static let compiledDefault = InventoryFlags(edit: true)
}

public struct InsightsFlags: RemoteConfigObjectValue {
    public var view: Bool
    public var export: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<InsightsFlags, Bool>)] = [
        (.insightsView, \.view), (.insightsExport, \.export)
    ]
    public static let compiledDefault = InsightsFlags(view: true, export: false)
}

public struct StaffFlags: RemoteConfigObjectValue {
    public var attendance: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<StaffFlags, Bool>)] = [
        (.staffAttendance, \.attendance)
    ]
    public static let compiledDefault = StaffFlags(attendance: true)
}

public struct OffersFlags: RemoteConfigObjectValue {
    public var messages: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<OffersFlags, Bool>)] = [
        (.offersMessages, \.messages)
    ]
    public static let compiledDefault = OffersFlags(messages: true)
}

public struct SummaryFlags: RemoteConfigObjectValue {
    public var whatsAppAuto: Bool

    enum CodingKeys: String, CodingKey {
        case whatsAppAuto = "whatsapp_auto"
    }

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<SummaryFlags, Bool>)] = [
        (.summaryWhatsAppAuto, \.whatsAppAuto)
    ]
    public static let compiledDefault = SummaryFlags(whatsAppAuto: false)
}

public struct PlanFlags: RemoteConfigObjectValue {
    public var staffAccounts: Bool
    public var reportsExport: Bool
    public var packages: Bool

    enum CodingKeys: String, CodingKey {
        case staffAccounts = "staff_accounts"
        case reportsExport = "reports_export"
        case packages
    }

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<PlanFlags, Bool>)] = [
        (.planStaffAccounts, \.staffAccounts), (.planReportsExport, \.reportsExport), (.planPackages, \.packages)
    ]
    public static let compiledDefault = PlanFlags(staffAccounts: false, reportsExport: false, packages: false)
}

public struct KillFlags: RemoteConfigObjectValue {
    public var syncWrites: Bool

    enum CodingKeys: String, CodingKey {
        case syncWrites = "sync_writes"
    }

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<KillFlags, Bool>)] = [
        (.killSyncWrites, \.syncWrites)
    ]
    public static let compiledDefault = KillFlags(syncWrites: false)
}

/// A standalone app module's one-field group — structurally identical to `SuppliersFlags`/
/// `ExpensesFlags`, but each module is still its own named, decodable type and its own Remote
/// Config parameter, so one module growing a second field later never touches the others.
public struct OrdersFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<OrdersFlags, Bool>)] = [
        (.orders, \.enabled)
    ]
    public static let compiledDefault = OrdersFlags(enabled: true)
}

public struct SuppliersFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<SuppliersFlags, Bool>)] = [
        (.suppliers, \.enabled)
    ]
    public static let compiledDefault = SuppliersFlags(enabled: true)
}

public struct ExpensesFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let leafFields: [(field: FeatureFlag<Bool>, path: WritableKeyPath<ExpensesFlags, Bool>)] = [
        (.expenses, \.enabled)
    ]
    public static let compiledDefault = ExpensesFlags(enabled: true)
}
