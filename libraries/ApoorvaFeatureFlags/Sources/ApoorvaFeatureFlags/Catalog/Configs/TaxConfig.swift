//
//  TaxConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `tax` group's decoded JSON object.
public struct TaxConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = TaxConfig(enabled: false)
}
