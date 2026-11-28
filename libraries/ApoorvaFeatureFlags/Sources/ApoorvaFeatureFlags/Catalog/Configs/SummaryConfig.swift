//
//  SummaryConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `summary` group's decoded JSON object.
public struct SummaryConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var whatsAppAuto: Bool

    enum CodingKeys: String, CodingKey {
        case whatsAppAuto = "whatsapp_auto"
    }

    public static let defaultValue = SummaryConfig(whatsAppAuto: false)
}
