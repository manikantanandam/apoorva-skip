//
//  BackupConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `backup` group's decoded JSON object.
public struct BackupConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = BackupConfig(enabled: false)
}
