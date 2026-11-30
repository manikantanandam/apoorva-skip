//
//  ExpensesConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `expenses` group's decoded JSON object — see `OrdersConfig` for why this one-field shape
/// is still its own named type rather than a shared struct.
public struct ExpensesConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = ExpensesConfig(enabled: true)
}
