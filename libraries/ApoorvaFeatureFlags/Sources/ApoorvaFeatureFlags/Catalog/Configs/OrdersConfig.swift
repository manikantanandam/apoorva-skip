//
//  OrdersConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `orders` group's decoded JSON object — a standalone app module's one-field config,
/// structurally identical to `SuppliersConfig`/`ExpensesConfig`, but each module is still its own
/// named, decodable type and its own Remote Config parameter, so one module growing a second field
/// later never touches the others.
public struct OrdersConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = OrdersConfig(enabled: true)
}
