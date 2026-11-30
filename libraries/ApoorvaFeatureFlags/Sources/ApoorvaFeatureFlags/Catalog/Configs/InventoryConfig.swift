//
//  InventoryConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `inventory` group's decoded JSON object.
public struct InventoryConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var edit: Bool

    public static let defaultValue = InventoryConfig(edit: true)
}
