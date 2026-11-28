//
//  RemoteConfigGroupValues.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A Remote Config group's decoded JSON object (e.g. `billing` → `{"credit_sales": true, ...}`).
/// Each type is plain `Codable` — `FeatureFlag<Value>` only requires `Decodable` to read it back via
/// `JSONDecoder`; `Encodable` is used by `RemoteConfigCatalogDefaults` and tests to build the
/// compiled-default JSON. Each also conforms to `RemoteConfigDefaultValue`, so `FeatureFlags` builds
/// its `defaultValue` from `compiledDefault` without it being passed in explicitly.

public struct AuthConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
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

public struct BillingConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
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

public struct PrintingConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var bluetooth: Bool

    public static let compiledDefault = PrintingConfig(bluetooth: false)
}

public struct InventoryConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var edit: Bool

    public static let compiledDefault = InventoryConfig(edit: true)
}

public struct InsightsConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var view: Bool
    public var export: Bool

    public static let compiledDefault = InsightsConfig(view: true, export: false)
}

public struct StaffConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var attendance: Bool

    public static let compiledDefault = StaffConfig(attendance: true)
}

public struct OffersConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var messages: Bool

    public static let compiledDefault = OffersConfig(messages: true)
}

public struct SummaryConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var whatsAppAuto: Bool

    enum CodingKeys: String, CodingKey {
        case whatsAppAuto = "whatsapp_auto"
    }

    public static let compiledDefault = SummaryConfig(whatsAppAuto: false)
}

public struct PlanConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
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

public struct KillConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var syncWrites: Bool

    enum CodingKeys: String, CodingKey {
        case syncWrites = "sync_writes"
    }

    public static let compiledDefault = KillConfig(syncWrites: false)
}

/// A standalone app module's one-field config — structurally identical to `SuppliersConfig`/
/// `ExpensesConfig`, but each module is still its own named, decodable type and its own Remote
/// Config parameter, so one module growing a second field later never touches the others.
public struct OrdersConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var enabled: Bool

    public static let compiledDefault = OrdersConfig(enabled: true)
}

public struct SuppliersConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var enabled: Bool

    public static let compiledDefault = SuppliersConfig(enabled: true)
}

public struct ExpensesConfig: Codable, Sendable, Equatable, RemoteConfigDefaultValue {
    public var enabled: Bool

    public static let compiledDefault = ExpensesConfig(enabled: true)
}
