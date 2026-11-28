//
//  RemoteConfigGroupValues.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A Remote Config group's decoded JSON object (e.g. `billing` → `{"credit_sales": true, ...}`).
public protocol RemoteConfigObjectValue: Codable, Sendable, Equatable {
    static var compiledDefault: Self { get }
}

public extension RemoteConfigObjectValue {
    /// How many of this config's bool properties are currently on — via `Mirror`, so adding a field
    /// never needs a second, hand-maintained list of its properties.
    var trueFieldCount: Int {
        Mirror(reflecting: self).children.compactMap { $0.value as? Bool }.filter { $0 }.count
    }
}

public struct AuthConfig: RemoteConfigObjectValue {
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

    public static let compiledDefault = AuthConfig(phoneOTP: false, emailPassword: true, google: false,
                                                    apple: false, emailVerificationRequired: true, registrationsOpen: true)
}

public struct BillingConfig: RemoteConfigObjectValue {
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

    public static let compiledDefault = BillingConfig(creditSales: true, returns: true, holdBills: true,
                                                       splitPayment: true, staffCommission: true,
                                                       calculatorMode: true, wholesalePrice: true, warranty: false)
}

public struct PrintingConfig: RemoteConfigObjectValue {
    public var bluetooth: Bool

    public static let compiledDefault = PrintingConfig(bluetooth: false)
}

public struct InventoryConfig: RemoteConfigObjectValue {
    public var edit: Bool

    public static let compiledDefault = InventoryConfig(edit: true)
}

public struct InsightsConfig: RemoteConfigObjectValue {
    public var view: Bool
    public var export: Bool

    public static let compiledDefault = InsightsConfig(view: true, export: false)
}

public struct StaffConfig: RemoteConfigObjectValue {
    public var attendance: Bool

    public static let compiledDefault = StaffConfig(attendance: true)
}

public struct OffersConfig: RemoteConfigObjectValue {
    public var messages: Bool

    public static let compiledDefault = OffersConfig(messages: true)
}

public struct SummaryConfig: RemoteConfigObjectValue {
    public var whatsAppAuto: Bool

    enum CodingKeys: String, CodingKey {
        case whatsAppAuto = "whatsapp_auto"
    }

    public static let compiledDefault = SummaryConfig(whatsAppAuto: false)
}

public struct PlanConfig: RemoteConfigObjectValue {
    public var staffAccounts: Bool
    public var reportsExport: Bool
    public var packages: Bool

    enum CodingKeys: String, CodingKey {
        case staffAccounts = "staff_accounts"
        case reportsExport = "reports_export"
        case packages
    }

    public static let compiledDefault = PlanConfig(staffAccounts: false, reportsExport: false, packages: false)
}

public struct KillConfig: RemoteConfigObjectValue {
    public var syncWrites: Bool

    enum CodingKeys: String, CodingKey {
        case syncWrites = "sync_writes"
    }

    public static let compiledDefault = KillConfig(syncWrites: false)
}

/// A standalone app module's one-field config — structurally identical to `SuppliersConfig`/
/// `ExpensesConfig`, but each module is still its own named, decodable type and its own Remote
/// Config parameter, so one module growing a second field later never touches the others.
public struct OrdersConfig: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let compiledDefault = OrdersConfig(enabled: true)
}

public struct SuppliersConfig: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let compiledDefault = SuppliersConfig(enabled: true)
}

public struct ExpensesConfig: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let compiledDefault = ExpensesConfig(enabled: true)
}
