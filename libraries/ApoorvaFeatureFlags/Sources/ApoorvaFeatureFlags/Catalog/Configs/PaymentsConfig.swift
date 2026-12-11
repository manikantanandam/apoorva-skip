//
//  PaymentsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `payments` group's decoded JSON object.
public struct PaymentsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = PaymentsConfig(enabled: false)
}
