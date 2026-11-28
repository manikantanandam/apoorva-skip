//
//  RemoteConfigKey.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// Every Remote Config parameter's literal key, kept separate from the flag declarations in
/// `FeatureFlags.swift` so the console parameter name is defined exactly once, independent of how
/// it's consumed.
public enum RemoteConfigKey: String {
    case auth, billing, printing, inventory, insights, staff, offers, summary, plan, kill, orders, suppliers, expenses
    case minAppVersion = "min_app_version"
    case syncIntervalSec = "sync.interval_sec"
}
