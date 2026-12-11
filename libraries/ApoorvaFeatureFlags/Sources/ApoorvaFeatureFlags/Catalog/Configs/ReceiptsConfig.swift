//
//  ReceiptsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `receipts` group's decoded JSON object.
public struct ReceiptsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = ReceiptsConfig(enabled: false)
}
