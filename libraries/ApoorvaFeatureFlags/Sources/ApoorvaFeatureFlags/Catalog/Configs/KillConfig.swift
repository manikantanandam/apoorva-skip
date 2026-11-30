//
//  KillConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `kill` group's decoded JSON object.
public struct KillConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var syncWrites: Bool

    enum CodingKeys: String, CodingKey {
        case syncWrites = "sync_writes"
    }

    public static let defaultValue = KillConfig(syncWrites: false)
}
