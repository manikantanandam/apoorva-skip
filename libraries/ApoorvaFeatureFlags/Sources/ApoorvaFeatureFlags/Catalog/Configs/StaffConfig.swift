//
//  StaffConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `staff` group's decoded JSON object.
public struct StaffConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var attendance: Bool

    public static let defaultValue = StaffConfig(attendance: true)
}
