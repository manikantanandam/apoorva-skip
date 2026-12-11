//
//  InventoryConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `inventory` group's decoded JSON object.
public struct InventoryConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var edit: Bool
    public var lowStockAlert: Bool

    enum CodingKeys: String, CodingKey {
        case edit
        case lowStockAlert = "low_stock_alert"
    }

    public static let defaultValue = InventoryConfig(edit: true, lowStockAlert: true)
}
