//
//  InvitationsConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `invitations` group's decoded JSON object.
public struct InvitationsConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var enabled: Bool

    public static let defaultValue = InvitationsConfig(enabled: true)
}
