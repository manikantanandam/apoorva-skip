//
//  FeatureFlags.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// One bool-valued field inside an object-kind `FeatureFlag`'s group (e.g. `billing.credit_sales`
/// inside the `billing` group). `key` is the org/store/role storage key — unchanged from the
/// pre-grouping flag catalogue, so `OrgSettings.Flags`/`Vertical.defaultFlags` need no migration.
public struct FeatureFlagLeafField: Sendable, Hashable {
    public let key: String
    public let jsonFieldName: String
    public let title: String
    public let defaultValue: Bool

    public init(key: String, jsonFieldName: String, title: String, defaultValue: Bool) {
        self.key = key
        self.jsonFieldName = jsonFieldName
        self.title = title
        self.defaultValue = defaultValue
    }
}

/// Identifies one leaf field within its owning group `FeatureFlag` — what `AppSession.isOn(_:)`/
/// `.access(_:)` take. Declared as static members below with the exact names the old per-leaf
/// `FeatureFlag` enum cases used, so existing call sites (`session.isOn(.creditSales)`) keep compiling.
public struct FeatureFlagLeaf: Sendable, Hashable {
    public let group: FeatureFlag
    public let field: FeatureFlagLeafField

    public init(group: FeatureFlag, field: FeatureFlagLeafField) {
        self.group = group
        self.field = field
    }

    public static func == (lhs: FeatureFlagLeaf, rhs: FeatureFlagLeaf) -> Bool { lhs.field.key == rhs.field.key }
    public func hash(into hasher: inout Hasher) { hasher.combine(field.key) }
}

public extension FeatureFlagLeaf {
    static let creditSales = FeatureFlagLeaf(group: .billing, field: BillingFlags.creditSalesField)
    static let returns = FeatureFlagLeaf(group: .billing, field: BillingFlags.returnsField)
    static let holdBills = FeatureFlagLeaf(group: .billing, field: BillingFlags.holdBillsField)
    static let splitPayment = FeatureFlagLeaf(group: .billing, field: BillingFlags.splitPaymentField)
    static let staffCommission = FeatureFlagLeaf(group: .billing, field: BillingFlags.staffCommissionField)
    static let calculatorMode = FeatureFlagLeaf(group: .billing, field: BillingFlags.calculatorModeField)
    static let wholesalePrice = FeatureFlagLeaf(group: .billing, field: BillingFlags.wholesalePriceField)
    static let warranty = FeatureFlagLeaf(group: .billing, field: BillingFlags.warrantyField)

    static let bluetoothPrinting = FeatureFlagLeaf(group: .printing, field: PrintingFlags.bluetoothField)

    static let inventoryEdit = FeatureFlagLeaf(group: .inventory, field: InventoryFlags.editField)

    static let insightsView = FeatureFlagLeaf(group: .insights, field: InsightsFlags.viewField)
    static let insightsExport = FeatureFlagLeaf(group: .insights, field: InsightsFlags.exportField)

    static let orders = FeatureFlagLeaf(group: .orders, field: OrdersFlags.enabledField)
    static let suppliers = FeatureFlagLeaf(group: .suppliers, field: SuppliersFlags.enabledField)
    static let expenses = FeatureFlagLeaf(group: .expenses, field: ExpensesFlags.enabledField)

    static let staffAttendance = FeatureFlagLeaf(group: .staff, field: StaffFlags.attendanceField)

    static let offersMessages = FeatureFlagLeaf(group: .offers, field: OffersFlags.messagesField)

    static let summaryWhatsAppAuto = FeatureFlagLeaf(group: .summary, field: SummaryFlags.whatsAppAutoField)

    static let planStaffAccounts = FeatureFlagLeaf(group: .plan, field: PlanFlags.staffAccountsField)
    static let planReportsExport = FeatureFlagLeaf(group: .plan, field: PlanFlags.reportsExportField)
    static let planPackages = FeatureFlagLeaf(group: .plan, field: PlanFlags.packagesField)

    static let killSyncWrites = FeatureFlagLeaf(group: .kill, field: KillFlags.syncWritesField)

    static let authPhoneOTP = FeatureFlagLeaf(group: .auth, field: AuthFlags.phoneOTPField)
    static let authEmailPassword = FeatureFlagLeaf(group: .auth, field: AuthFlags.emailPasswordField)
    static let authGoogle = FeatureFlagLeaf(group: .auth, field: AuthFlags.googleField)
    static let authApple = FeatureFlagLeaf(group: .auth, field: AuthFlags.appleField)
    static let authEmailVerificationRequired = FeatureFlagLeaf(group: .auth, field: AuthFlags.emailVerificationRequiredField)
    static let authRegistrationsOpen = FeatureFlagLeaf(group: .auth, field: AuthFlags.registrationsOpenField)

    static let allLeaves: [FeatureFlagLeaf] = [
        .creditSales, .returns, .holdBills, .splitPayment, .staffCommission, .calculatorMode, .wholesalePrice, .warranty,
        .bluetoothPrinting,
        .inventoryEdit,
        .insightsView, .insightsExport,
        .orders, .suppliers, .expenses,
        .staffAttendance,
        .offersMessages,
        .summaryWhatsAppAuto,
        .planStaffAccounts, .planReportsExport, .planPackages,
        .killSyncWrites,
        .authPhoneOTP, .authEmailPassword, .authGoogle, .authApple, .authEmailVerificationRequired, .authRegistrationsOpen
    ]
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
