//
//  AuthConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The `auth` group's decoded JSON object.
public struct AuthConfig: Codable, Sendable, Equatable, FeatureFlagDefaultValue {
    public var phoneOTP: Bool
    public var emailPassword: Bool
    public var google: Bool
    public var apple: Bool
    public var emailVerificationRequired: Bool
    public var registrationsOpen: Bool

    enum CodingKeys: String, CodingKey {
        case phoneOTP = "phone_otp"
        case emailPassword = "email_password"
        case google
        case apple
        case emailVerificationRequired = "email_verification_required"
        case registrationsOpen = "registrations_open"
    }

    public static let defaultValue = AuthConfig(phoneOTP: false, emailPassword: true, google: false,
                                                 apple: false, emailVerificationRequired: true, registrationsOpen: true)
}
