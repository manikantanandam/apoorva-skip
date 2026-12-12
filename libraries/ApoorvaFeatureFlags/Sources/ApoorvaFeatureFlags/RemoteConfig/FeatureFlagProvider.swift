//
//  FeatureFlagProvider.swift
//  ApoorvaFeatureFlags
//

import Foundation
import SwiftUI

/// The single public type this package exposes. Everything else in `ApoorvaFeatureFlags` —
/// `FeatureFlagManager`, the raw `FeatureFlag<Value>`/`FeatureFlags` catalogue, the
/// `RemoteConfigServicing` conformers, the Developer Settings view/view model — is `internal`; only
/// the 13 `*Config` model structs these typed properties return are public too, since they're part
/// of this type's signature.
///
/// Construct one with `live(isUITesting:)` (production/`AppContainer`) or `test(...)` (previews,
/// unit tests in other packages — pass only the configs a test cares about; everything else keeps
/// its compiled default). Read flags through the named properties below; call `fetchAndActivate()`
/// to refresh them from the remote provider; call `makeOverridesView(onChange:)` to get the
/// Developer Settings editor as an opaque view.
@MainActor
public final class FeatureFlagProvider {
    private let manager: FeatureFlagManager

    init(manager: FeatureFlagManager) {
        self.manager = manager
    }

    /// Wires the real (or UI-testing fake) remote config provider, exactly as `ServicesContainer`
    /// used to. `isUITesting` is passed in rather than read here because `ApoorvaFeatureFlags` sits
    /// below `ApoorvaAppCore` in the dependency graph and can't see its `UITestingConfig`.
    public static func live(isUITesting: Bool) -> FeatureFlagProvider {
        let service: RemoteConfigServicing
        if isUITesting {
            let fake = FakeRemoteConfigService()
            fake.setDefaults(FeatureFlagCatalog.remoteConfigDefaults())
            service = fake
        } else {
            #if DEBUG
            // Debug builds always hit the network so console changes show up immediately.
            let firebase = FirebaseRemoteConfigService(minimumFetchInterval: 0)
            #else
            let firebase = FirebaseRemoteConfigService()
            #endif
            firebase.setDefaults(FeatureFlagCatalog.remoteConfigDefaults())
            service = firebase
        }
        let manager = FeatureFlagManager(service: service, overrideStore: UserDefaultsFeatureFlagOverrideStore())
        return FeatureFlagProvider(manager: manager)
    }

    /// For previews and unit tests outside this package: an in-memory provider seeded with whichever
    /// configs/scalars the caller passes; anything left out keeps its compiled default.
    public static func test(
        auth: AuthConfig = .defaultValue,
        billing: BillingConfig = .defaultValue,
        printing: PrintingConfig = .defaultValue,
        inventory: InventoryConfig = .defaultValue,
        insights: InsightsConfig = .defaultValue,
        staff: StaffConfig = .defaultValue,
        offers: OffersConfig = .defaultValue,
        summary: SummaryConfig = .defaultValue,
        plan: PlanConfig = .defaultValue,
        kill: KillConfig = .defaultValue,
        orders: OrdersConfig = .defaultValue,
        suppliers: SuppliersConfig = .defaultValue,
        expenses: ExpensesConfig = .defaultValue,
        notifications: NotificationsConfig = .defaultValue,
        signedInDevices: SignedInDevicesConfig = .defaultValue,
        language: LanguageConfig = .defaultValue,
        signInMethods: SignInMethodsConfig = .defaultValue,
        receipts: ReceiptsConfig = .defaultValue,
        tax: TaxConfig = .defaultValue,
        payments: PaymentsConfig = .defaultValue,
        backup: BackupConfig = .defaultValue,
        admin: AdminConfig = .defaultValue,
        customer: CustomerConfig = .defaultValue,
        cashflow: CashflowConfig = .defaultValue,
        invitations: InvitationsConfig = .defaultValue,
        help: HelpConfig = .defaultValue,
        design: DesignConfig = .defaultValue,
        inAppPurchases: InAppPurchasesConfig = .defaultValue,
        minAppVersion: String = FeatureFlagProvider.defaultMinAppVersion,
        syncIntervalSec: Double = FeatureFlagProvider.defaultSyncIntervalSec
    ) -> FeatureFlagProvider {
        let service = NoOpRemoteConfigService()
        service.setDefaults([
            FeatureFlags.auth.key: .json(encoded(auth)),
            FeatureFlags.billing.key: .json(encoded(billing)),
            FeatureFlags.printing.key: .json(encoded(printing)),
            FeatureFlags.inventory.key: .json(encoded(inventory)),
            FeatureFlags.insights.key: .json(encoded(insights)),
            FeatureFlags.staff.key: .json(encoded(staff)),
            FeatureFlags.offers.key: .json(encoded(offers)),
            FeatureFlags.summary.key: .json(encoded(summary)),
            FeatureFlags.plan.key: .json(encoded(plan)),
            FeatureFlags.kill.key: .json(encoded(kill)),
            FeatureFlags.orders.key: .json(encoded(orders)),
            FeatureFlags.suppliers.key: .json(encoded(suppliers)),
            FeatureFlags.expenses.key: .json(encoded(expenses)),
            FeatureFlags.notifications.key: .json(encoded(notifications)),
            FeatureFlags.signedInDevices.key: .json(encoded(signedInDevices)),
            FeatureFlags.language.key: .json(encoded(language)),
            FeatureFlags.signInMethods.key: .json(encoded(signInMethods)),
            FeatureFlags.receipts.key: .json(encoded(receipts)),
            FeatureFlags.tax.key: .json(encoded(tax)),
            FeatureFlags.payments.key: .json(encoded(payments)),
            FeatureFlags.backup.key: .json(encoded(backup)),
            FeatureFlags.admin.key: .json(encoded(admin)),
            FeatureFlags.customer.key: .json(encoded(customer)),
            FeatureFlags.cashflow.key: .json(encoded(cashflow)),
            FeatureFlags.invitations.key: .json(encoded(invitations)),
            FeatureFlags.help.key: .json(encoded(help)),
            FeatureFlags.design.key: .json(encoded(design)),
            FeatureFlags.inAppPurchases.key: .json(encoded(inAppPurchases)),
            FeatureFlags.minAppVersion.key: .string(minAppVersion),
            FeatureFlags.syncIntervalSec.key: .number(syncIntervalSec)
        ])
        return FeatureFlagProvider(manager: FeatureFlagManager(service: service))
    }

    private static func encoded<Value: Encodable>(_ value: Value) -> Data {
        (try? JSONEncoder().encode(value)) ?? Data()
    }

    /// Exposed only so `test(...)`'s default parameter values can reference them — a default value
    /// must be at least as visible as the function, and `FeatureFlags`/`FeatureFlag.defaultValue`
    /// are internal.
    public static var defaultMinAppVersion: String { FeatureFlags.minAppVersion.defaultValue }
    public static var defaultSyncIntervalSec: Double { FeatureFlags.syncIntervalSec.defaultValue }

    public var authConfig: AuthConfig { manager.object(FeatureFlags.auth) }
    public var billingConfig: BillingConfig { manager.object(FeatureFlags.billing) }
    public var printingConfig: PrintingConfig { manager.object(FeatureFlags.printing) }
    public var inventoryConfig: InventoryConfig { manager.object(FeatureFlags.inventory) }
    public var insightsConfig: InsightsConfig { manager.object(FeatureFlags.insights) }
    public var staffConfig: StaffConfig { manager.object(FeatureFlags.staff) }
    public var offersConfig: OffersConfig { manager.object(FeatureFlags.offers) }
    public var summaryConfig: SummaryConfig { manager.object(FeatureFlags.summary) }
    public var planConfig: PlanConfig { manager.object(FeatureFlags.plan) }
    public var killConfig: KillConfig { manager.object(FeatureFlags.kill) }
    public var ordersConfig: OrdersConfig { manager.object(FeatureFlags.orders) }
    public var suppliersConfig: SuppliersConfig { manager.object(FeatureFlags.suppliers) }
    public var expensesConfig: ExpensesConfig { manager.object(FeatureFlags.expenses) }
    public var notificationsConfig: NotificationsConfig { manager.object(FeatureFlags.notifications) }
    public var signedInDevicesConfig: SignedInDevicesConfig { manager.object(FeatureFlags.signedInDevices) }
    public var languageConfig: LanguageConfig { manager.object(FeatureFlags.language) }
    public var signInMethodsConfig: SignInMethodsConfig { manager.object(FeatureFlags.signInMethods) }
    public var receiptsConfig: ReceiptsConfig { manager.object(FeatureFlags.receipts) }
    public var taxConfig: TaxConfig { manager.object(FeatureFlags.tax) }
    public var paymentsConfig: PaymentsConfig { manager.object(FeatureFlags.payments) }
    public var backupConfig: BackupConfig { manager.object(FeatureFlags.backup) }
    public var adminConfig: AdminConfig { manager.object(FeatureFlags.admin) }
    public var customerConfig: CustomerConfig { manager.object(FeatureFlags.customer) }
    public var cashflowConfig: CashflowConfig { manager.object(FeatureFlags.cashflow) }
    public var invitationsConfig: InvitationsConfig { manager.object(FeatureFlags.invitations) }
    public var helpConfig: HelpConfig { manager.object(FeatureFlags.help) }
    public var designConfig: DesignConfig { manager.object(FeatureFlags.design) }
    public var inAppPurchasesConfig: InAppPurchasesConfig { manager.object(FeatureFlags.inAppPurchases) }

    public var minAppVersion: String { manager.minAppVersion }
    public var syncIntervalSec: Double { manager.number(FeatureFlags.syncIntervalSec) }

    /// Re-fetches from the remote provider and re-resolves every flag.
    public func fetchAndActivate() async throws {
        try await manager.fetchAndActivate()
    }

    /// The Developer Settings flag-override editor, as an opaque view so callers never need
    /// `FlagOverridesView`/`FlagOverridesViewModel` themselves.
    public func makeOverridesView(onChange: @escaping () -> Void) -> AnyView {
        AnyView(FlagOverridesView(viewModel: FlagOverridesViewModel(featureFlagManager: manager, onChange: onChange)))
    }
}
