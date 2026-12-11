//
//  AdminAccessPolicy.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaModels

public enum AdminAccessDecision: Equatable, Sendable {
    case allowed
    case denied(AdminAccessDenial)
}

public enum AdminAccessDenial: Equatable, Sendable {
    case notSignedIn
    case accountDisabled
    case notSuperAdmin

    public var message: String {
        switch self {
        case .notSignedIn: "Sign in to continue."
        case .accountDisabled: "This account has been disabled."
        case .notSuperAdmin: "This console is only available to platform administrators."
        }
    }
}

/// Client-side gate for the admin console. Mirrors the `super_admin` check in `firebase/firestore.rules`,
/// which remains the actual enforcement; this only keeps non-admins out of the UI.
public struct AdminAccessPolicy: Sendable {
    public init() {}

    public func evaluate(_ user: AppUser?) -> AdminAccessDecision {
        guard let user else { return .denied(.notSignedIn) }
        guard !user.isDeleted else { return .denied(.accountDisabled) }
        guard user.role == .superAdmin else { return .denied(.notSuperAdmin) }
        return .allowed
    }
}
