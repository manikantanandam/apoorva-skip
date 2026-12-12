//
//  InsightsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `insights` group's decoded JSON object.
public struct InsightsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool
    public var view: Bool
    public var export: Bool

    public static let defaultValue = InsightsConfig(enabled: true, view: true, export: false)
}
