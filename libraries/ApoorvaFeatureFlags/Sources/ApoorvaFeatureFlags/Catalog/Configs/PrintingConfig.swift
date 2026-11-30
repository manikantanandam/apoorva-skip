//
//  PrintingConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `printing` group's decoded JSON object.
public struct PrintingConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var bluetooth: Bool

    public static let defaultValue = PrintingConfig(bluetooth: false)
}
