//
//  SignedInDevicesConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `signed_in_devices` group's decoded JSON object.
public struct SignedInDevicesConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = SignedInDevicesConfig(enabled: false)
}
