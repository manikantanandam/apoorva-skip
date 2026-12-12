//
//  AdminConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `admin` group's decoded JSON object.
public struct AdminConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = AdminConfig(enabled: true)
}
