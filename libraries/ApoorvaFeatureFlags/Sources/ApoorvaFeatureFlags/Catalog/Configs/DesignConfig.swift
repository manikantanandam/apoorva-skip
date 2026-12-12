//
//  DesignConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `design` group's decoded JSON object.
public struct DesignConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = DesignConfig(enabled: true)
}
