//
//  CashflowConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `cashflow` group's decoded JSON object.
public struct CashflowConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = CashflowConfig(enabled: true)
}
