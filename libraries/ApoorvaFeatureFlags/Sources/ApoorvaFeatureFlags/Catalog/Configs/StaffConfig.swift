//
//  StaffConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `staff` group's decoded JSON object.
public struct StaffConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool
    public var attendance: Bool
    public var salary: Bool

    public static let defaultValue = StaffConfig(enabled: true, attendance: true, salary: true)
}
