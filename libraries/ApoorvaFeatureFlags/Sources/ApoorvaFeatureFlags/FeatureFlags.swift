//
//  FeatureFlags.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every bool leaf field, declared once as `FeatureFlag<Bool>` with the exact same static names the
/// old per-leaf `FeatureFlag` enum cases used, so existing call sites (`session.isOn(.creditSales)`)
/// keep compiling — Swift infers `FeatureFlag<Bool>` from `isOn`'s parameter type. `key` is the
/// org/store/role storage key, unchanged from the pre-grouping flag catalogue, so `OrgSettings.Flags`/
/// `Vertical.defaultFlags` need no migration.
public extension FeatureFlag where Value == Bool {
    static let creditSales = FeatureFlag(key: "billing.credit_sales", title: "Billing · Credit Sales", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "credit_sales")
    static let returns = FeatureFlag(key: "billing.returns", title: "Billing · Returns", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "returns")
    static let holdBills = FeatureFlag(key: "billing.hold_bills", title: "Billing · Hold Bills", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "hold_bills")
    static let splitPayment = FeatureFlag(key: "billing.split_payment", title: "Billing · Split Payment", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "split_payment")
    static let staffCommission = FeatureFlag(key: "billing.staff_commission", title: "Billing · Staff Commission", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "staff_commission")
    static let calculatorMode = FeatureFlag(key: "billing.calculator_mode", title: "Billing · Calculator Mode", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "calculator_mode")
    static let wholesalePrice = FeatureFlag(key: "billing.wholesale_price", title: "Billing · Wholesale Price", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "billing", jsonFieldName: "wholesale_price")
    static let warranty = FeatureFlag(key: "billing.warranty", title: "Billing · Warranty", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "billing", jsonFieldName: "warranty")

    static let bluetoothPrinting = FeatureFlag(key: "printing.bluetooth", title: "Printing · Bluetooth", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "printing", jsonFieldName: "bluetooth")

    static let inventoryEdit = FeatureFlag(key: "inventory.edit", title: "Inventory · Edit", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "inventory", jsonFieldName: "edit")

    static let insightsView = FeatureFlag(key: "insights.view", title: "Insights · View", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "insights", jsonFieldName: "view")
    static let insightsExport = FeatureFlag(key: "insights.export", title: "Insights · Export", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "insights", jsonFieldName: "export")

    static let orders = FeatureFlag(key: "orders", title: "Orders", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "orders", jsonFieldName: "enabled")
    static let suppliers = FeatureFlag(key: "suppliers", title: "Suppliers", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "suppliers", jsonFieldName: "enabled")
    static let expenses = FeatureFlag(key: "expenses", title: "Expenses", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "expenses", jsonFieldName: "enabled")

    static let staffAttendance = FeatureFlag(key: "staff.attendance", title: "Staff · Attendance", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "staff", jsonFieldName: "attendance")

    static let offersMessages = FeatureFlag(key: "offers.messages", title: "Offers · Messages", kind: .bool,
        isAppOnly: false, defaultValue: true, groupKey: "offers", jsonFieldName: "messages")

    static let summaryWhatsAppAuto = FeatureFlag(key: "summary.whatsapp_auto", title: "Summary · WhatsApp Auto", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "summary", jsonFieldName: "whatsapp_auto")

    static let planStaffAccounts = FeatureFlag(key: "plan.staff_accounts", title: "Plan · Staff Accounts", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "plan", jsonFieldName: "staff_accounts")
    static let planReportsExport = FeatureFlag(key: "plan.reports_export", title: "Plan · Reports Export", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "plan", jsonFieldName: "reports_export")
    static let planPackages = FeatureFlag(key: "plan.packages", title: "Plan · Packages", kind: .bool,
        isAppOnly: false, defaultValue: false, groupKey: "plan", jsonFieldName: "packages")

    static let killSyncWrites = FeatureFlag(key: "kill.sync_writes", title: "Kill · Sync Writes", kind: .bool,
        isAppOnly: true, defaultValue: false, groupKey: "kill", jsonFieldName: "sync_writes")

    static let authPhoneOTP = FeatureFlag(key: "auth.phone_otp", title: "Auth · Phone OTP", kind: .bool,
        isAppOnly: true, defaultValue: false, groupKey: "auth", jsonFieldName: "phone_otp")
    static let authEmailPassword = FeatureFlag(key: "auth.email_password", title: "Auth · Email Password", kind: .bool,
        isAppOnly: true, defaultValue: true, groupKey: "auth", jsonFieldName: "email_password")
    static let authGoogle = FeatureFlag(key: "auth.google", title: "Auth · Google", kind: .bool,
        isAppOnly: true, defaultValue: false, groupKey: "auth", jsonFieldName: "google")
    static let authApple = FeatureFlag(key: "auth.apple", title: "Auth · Apple", kind: .bool,
        isAppOnly: true, defaultValue: false, groupKey: "auth", jsonFieldName: "apple")
    static let authEmailVerificationRequired = FeatureFlag(key: "auth.email_verification_required",
        title: "Auth · Email Verification Required", kind: .bool, isAppOnly: true, defaultValue: true,
        groupKey: "auth", jsonFieldName: "email_verification_required")
    static let authRegistrationsOpen = FeatureFlag(key: "auth.registrations_open", title: "Auth · Registrations Open",
        kind: .bool, isAppOnly: true, defaultValue: true, groupKey: "auth", jsonFieldName: "registrations_open")
}

public enum FlagSource: String, Sendable, Equatable {
    case compiled, app, org, store, role
}

public struct FlagResolution: Sendable, Equatable {
    public let isOn: Bool
    public let source: FlagSource
}

/// Pure flag resolution. Start from the app value (or compiled default), and each lower level (org → store → role) may only
/// turn a flag *off*, never back on — except where the app default is off, in which case the
/// org may opt in (e.g. `billing.warranty`).
public enum FlagResolver {
    public static func resolve(leafKey: String,
                               isAppOnly: Bool,
                               compiledDefault: Bool,
                               app: [String: Bool] = [:],
                               org: [String: Bool] = [:],
                               store: [String: Bool] = [:],
                               role: [String: Bool] = [:]) -> FlagResolution {
        var value = compiledDefault
        var source = FlagSource.compiled
        if let appValue = app[leafKey] {
            value = appValue
            source = .app
        }
        guard !isAppOnly else { return FlagResolution(isOn: value, source: source) }

        if let orgValue = org[leafKey], orgValue != value {
            // Orgs can switch off anything. They can switch on an opt-in feature only when the platform left it unset.
            if !orgValue || (!compiledDefault && app[leafKey] == nil) {
                value = orgValue
                source = .org
            }
        }
        for (level, values) in [(FlagSource.store, store), (.role, role)] {
            if values[leafKey] == false && value {
                value = false
                source = level
            }
        }
        return FlagResolution(isOn: value, source: source)
    }
}
