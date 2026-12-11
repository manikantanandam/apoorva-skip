//
//  SignInMethodsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `sign_in_methods` group's decoded JSON object.
public struct SignInMethodsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = SignInMethodsConfig(enabled: false)
}
