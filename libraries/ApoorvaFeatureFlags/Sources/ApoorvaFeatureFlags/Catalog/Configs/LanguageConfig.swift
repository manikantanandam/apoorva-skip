//
//  LanguageConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `language` group's decoded JSON object.
public struct LanguageConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = LanguageConfig(enabled: false)
}
