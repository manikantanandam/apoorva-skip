//
//  OffersConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `offers` group's decoded JSON object.
public struct OffersConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool
    public var messages: Bool

    public static let defaultValue = OffersConfig(enabled: true, messages: true)
}
