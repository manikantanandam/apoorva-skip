//
//  CustomerConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `customer` group's decoded JSON object.
public struct CustomerConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = CustomerConfig(enabled: true)
}
