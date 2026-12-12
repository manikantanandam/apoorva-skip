//
//  FeatureFlagKey.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config parameter's literal key, kept separate from the flag declarations in
/// `FeatureFlags.swift` so the console parameter name is defined exactly once, independent of how
/// it's consumed.
enum FeatureFlagKey: String {
    case auth, billing, printing, inventory, insights, staff, offers, summary, plan, kill, orders, suppliers, expenses, notifications
    case language, receipts, tax, payments, backup, admin, customer, cashflow, invitations, help, design
    case signedInDevices = "signed_in_devices"
    case signInMethods = "sign_in_methods"
    case inAppPurchases = "in_app_purchases"
    case minAppVersion = "min_app_version"
    case syncIntervalSec = "sync_interval_sec"
}
