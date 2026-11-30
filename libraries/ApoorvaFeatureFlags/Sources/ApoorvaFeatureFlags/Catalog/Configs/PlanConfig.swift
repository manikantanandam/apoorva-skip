//
//  PlanConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `plan` group's decoded JSON object.
public struct PlanConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var staffAccounts: Bool
    public var reportsExport: Bool
    public var packages: Bool

    enum CodingKeys: String, CodingKey {
        case staffAccounts = "staff_accounts"
        case reportsExport = "reports_export"
        case packages
    }

    public static let defaultValue = PlanConfig(staffAccounts: false, reportsExport: false, packages: false)
}
