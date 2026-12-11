//
//  InAppPurchasesConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `in_app_purchases` group's decoded JSON object.
public struct InAppPurchasesConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = InAppPurchasesConfig(enabled: false)
}
