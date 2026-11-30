//
//  FeatureFlagProvider.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The public, read-only surface this package exposes to the rest of the app: one named, typed
/// property per catalogue flag, each a thin wrapper over `FeatureFlagManager.object(_:)`/`string(_:)`/
/// `number(_:)`. Callers outside `ApoorvaFeatureFlags` (e.g. `AppSession`) read flags through this
/// instead of reaching for `FeatureFlagManager` directly or holding onto a raw `FeatureFlag<Value>`.
/// Developer Settings is the one exception — it still talks to `FeatureFlagManager` directly, since
/// overriding/resetting/fetching is management, not a flag read.
@MainActor
public final class FeatureFlagProvider {
    private let manager: FeatureFlagManager

    public init(manager: FeatureFlagManager) {
        self.manager = manager
    }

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

    public var minAppVersion: String { manager.minAppVersion }
    public var syncIntervalSec: Double { manager.number(FeatureFlags.syncIntervalSec) }
}
