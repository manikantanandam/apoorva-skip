//
//  InventoryConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `inventory` group's decoded JSON object.
public struct InventoryConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var edit: Bool
    public var lowStockAlert: Bool
    public var reorder: Bool
    public var stockCount: Bool

    enum CodingKeys: String, CodingKey {
        case edit
        case lowStockAlert = "low_stock_alert"
        case reorder
        case stockCount = "stock_count"
    }

    public static let defaultValue = InventoryConfig(edit: true, lowStockAlert: true, reorder: true, stockCount: false)
}
