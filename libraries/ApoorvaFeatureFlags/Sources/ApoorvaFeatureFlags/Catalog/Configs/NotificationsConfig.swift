//
//  NotificationsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `notifications` group's decoded JSON object.
public struct NotificationsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    enum CodingKeys: String, CodingKey {
        case enabled
    }

    public static let defaultValue = NotificationsConfig(enabled: false)
}
