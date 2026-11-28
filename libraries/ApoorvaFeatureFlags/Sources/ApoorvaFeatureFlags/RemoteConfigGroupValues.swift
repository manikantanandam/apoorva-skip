//
//  RemoteConfigGroupValues.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A Remote Config group's decoded JSON object (e.g. `billing` → `{"credit_sales": true, ...}`).
/// Each conforming type declares its own bool leaf fields explicitly — no field name is ever
/// derived by slicing a key string at runtime.
public protocol RemoteConfigObjectValue: Codable, Sendable, Equatable {
    static var leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<Self, Bool>)] { get }
    static var compiledDefault: Self { get }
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

    public static let phoneOTPField = FeatureFlagLeafField(key: "auth.phone_otp", jsonFieldName: "phone_otp", title: "Auth · Phone OTP", defaultValue: false)
    public static let emailPasswordField = FeatureFlagLeafField(key: "auth.email_password", jsonFieldName: "email_password", title: "Auth · Email Password", defaultValue: true)
    public static let googleField = FeatureFlagLeafField(key: "auth.google", jsonFieldName: "google", title: "Auth · Google", defaultValue: false)
    public static let appleField = FeatureFlagLeafField(key: "auth.apple", jsonFieldName: "apple", title: "Auth · Apple", defaultValue: false)
    public static let emailVerificationRequiredField = FeatureFlagLeafField(key: "auth.email_verification_required", jsonFieldName: "email_verification_required", title: "Auth · Email Verification Required", defaultValue: true)
    public static let registrationsOpenField = FeatureFlagLeafField(key: "auth.registrations_open", jsonFieldName: "registrations_open", title: "Auth · Registrations Open", defaultValue: true)

    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<AuthFlags, Bool>)] = [
        (phoneOTPField, \.phoneOTP), (emailPasswordField, \.emailPassword), (googleField, \.google),
        (appleField, \.apple), (emailVerificationRequiredField, \.emailVerificationRequired),
        (registrationsOpenField, \.registrationsOpen)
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

    public static let creditSalesField = FeatureFlagLeafField(key: "billing.credit_sales", jsonFieldName: "credit_sales", title: "Billing · Credit Sales", defaultValue: true)
    public static let returnsField = FeatureFlagLeafField(key: "billing.returns", jsonFieldName: "returns", title: "Billing · Returns", defaultValue: true)
    public static let holdBillsField = FeatureFlagLeafField(key: "billing.hold_bills", jsonFieldName: "hold_bills", title: "Billing · Hold Bills", defaultValue: true)
    public static let splitPaymentField = FeatureFlagLeafField(key: "billing.split_payment", jsonFieldName: "split_payment", title: "Billing · Split Payment", defaultValue: true)
    public static let staffCommissionField = FeatureFlagLeafField(key: "billing.staff_commission", jsonFieldName: "staff_commission", title: "Billing · Staff Commission", defaultValue: true)
    public static let calculatorModeField = FeatureFlagLeafField(key: "billing.calculator_mode", jsonFieldName: "calculator_mode", title: "Billing · Calculator Mode", defaultValue: true)
    public static let wholesalePriceField = FeatureFlagLeafField(key: "billing.wholesale_price", jsonFieldName: "wholesale_price", title: "Billing · Wholesale Price", defaultValue: true)
    public static let warrantyField = FeatureFlagLeafField(key: "billing.warranty", jsonFieldName: "warranty", title: "Billing · Warranty", defaultValue: false)

    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<BillingFlags, Bool>)] = [
        (creditSalesField, \.creditSales), (returnsField, \.returns), (holdBillsField, \.holdBills),
        (splitPaymentField, \.splitPayment), (staffCommissionField, \.staffCommission),
        (calculatorModeField, \.calculatorMode), (wholesalePriceField, \.wholesalePrice), (warrantyField, \.warranty)
    ]

    public static let compiledDefault = BillingFlags(creditSales: true, returns: true, holdBills: true,
                                                      splitPayment: true, staffCommission: true,
                                                      calculatorMode: true, wholesalePrice: true, warranty: false)
}

public struct PrintingFlags: RemoteConfigObjectValue {
    public var bluetooth: Bool

    public static let bluetoothField = FeatureFlagLeafField(key: "printing.bluetooth", jsonFieldName: "bluetooth", title: "Printing · Bluetooth", defaultValue: false)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<PrintingFlags, Bool>)] = [
        (bluetoothField, \.bluetooth)
    ]
    public static let compiledDefault = PrintingFlags(bluetooth: false)
}

public struct InventoryFlags: RemoteConfigObjectValue {
    public var edit: Bool

    public static let editField = FeatureFlagLeafField(key: "inventory.edit", jsonFieldName: "edit", title: "Inventory · Edit", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<InventoryFlags, Bool>)] = [
        (editField, \.edit)
    ]
    public static let compiledDefault = InventoryFlags(edit: true)
}

public struct InsightsFlags: RemoteConfigObjectValue {
    public var view: Bool
    public var export: Bool

    public static let viewField = FeatureFlagLeafField(key: "insights.view", jsonFieldName: "view", title: "Insights · View", defaultValue: true)
    public static let exportField = FeatureFlagLeafField(key: "insights.export", jsonFieldName: "export", title: "Insights · Export", defaultValue: false)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<InsightsFlags, Bool>)] = [
        (viewField, \.view), (exportField, \.export)
    ]
    public static let compiledDefault = InsightsFlags(view: true, export: false)
}

public struct StaffFlags: RemoteConfigObjectValue {
    public var attendance: Bool

    public static let attendanceField = FeatureFlagLeafField(key: "staff.attendance", jsonFieldName: "attendance", title: "Staff · Attendance", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<StaffFlags, Bool>)] = [
        (attendanceField, \.attendance)
    ]
    public static let compiledDefault = StaffFlags(attendance: true)
}

public struct OffersFlags: RemoteConfigObjectValue {
    public var messages: Bool

    public static let messagesField = FeatureFlagLeafField(key: "offers.messages", jsonFieldName: "messages", title: "Offers · Messages", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<OffersFlags, Bool>)] = [
        (messagesField, \.messages)
    ]
    public static let compiledDefault = OffersFlags(messages: true)
}

public struct SummaryFlags: RemoteConfigObjectValue {
    public var whatsAppAuto: Bool

    enum CodingKeys: String, CodingKey {
        case whatsAppAuto = "whatsapp_auto"
    }

    public static let whatsAppAutoField = FeatureFlagLeafField(key: "summary.whatsapp_auto", jsonFieldName: "whatsapp_auto", title: "Summary · WhatsApp Auto", defaultValue: false)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<SummaryFlags, Bool>)] = [
        (whatsAppAutoField, \.whatsAppAuto)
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

    public static let staffAccountsField = FeatureFlagLeafField(key: "plan.staff_accounts", jsonFieldName: "staff_accounts", title: "Plan · Staff Accounts", defaultValue: false)
    public static let reportsExportField = FeatureFlagLeafField(key: "plan.reports_export", jsonFieldName: "reports_export", title: "Plan · Reports Export", defaultValue: false)
    public static let packagesField = FeatureFlagLeafField(key: "plan.packages", jsonFieldName: "packages", title: "Plan · Packages", defaultValue: false)

    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<PlanFlags, Bool>)] = [
        (staffAccountsField, \.staffAccounts), (reportsExportField, \.reportsExport), (packagesField, \.packages)
    ]
    public static let compiledDefault = PlanFlags(staffAccounts: false, reportsExport: false, packages: false)
}

public struct KillFlags: RemoteConfigObjectValue {
    public var syncWrites: Bool

    enum CodingKeys: String, CodingKey {
        case syncWrites = "sync_writes"
    }

    public static let syncWritesField = FeatureFlagLeafField(key: "kill.sync_writes", jsonFieldName: "sync_writes", title: "Kill · Sync Writes", defaultValue: false)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<KillFlags, Bool>)] = [
        (syncWritesField, \.syncWrites)
    ]
    public static let compiledDefault = KillFlags(syncWrites: false)
}

/// A standalone app module's one-field group — structurally identical to `SuppliersFlags`/
/// `ExpensesFlags`, but each module is still its own named, decodable type and its own Remote
/// Config parameter, so one module growing a second field later never touches the others.
public struct OrdersFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let enabledField = FeatureFlagLeafField(key: "orders", jsonFieldName: "enabled", title: "Orders", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<OrdersFlags, Bool>)] = [
        (enabledField, \.enabled)
    ]
    public static let compiledDefault = OrdersFlags(enabled: true)
}

public struct SuppliersFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let enabledField = FeatureFlagLeafField(key: "suppliers", jsonFieldName: "enabled", title: "Suppliers", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<SuppliersFlags, Bool>)] = [
        (enabledField, \.enabled)
    ]
    public static let compiledDefault = SuppliersFlags(enabled: true)
}

public struct ExpensesFlags: RemoteConfigObjectValue {
    public var enabled: Bool

    public static let enabledField = FeatureFlagLeafField(key: "expenses", jsonFieldName: "enabled", title: "Expenses", defaultValue: true)
    public static let leafFields: [(field: FeatureFlagLeafField, path: WritableKeyPath<ExpensesFlags, Bool>)] = [
        (enabledField, \.enabled)
    ]
    public static let compiledDefault = ExpensesFlags(enabled: true)
}
