//
//  HelpConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `help` group's decoded JSON object.
public struct HelpConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = HelpConfig(enabled: true)
}
