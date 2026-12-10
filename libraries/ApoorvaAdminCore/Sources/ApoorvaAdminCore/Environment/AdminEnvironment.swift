//
//  AdminEnvironment.swift
//  ApoorvaAdminCore
//

import Foundation

/// Which backend the admin console is pointed at. Always shown in the UI so a prod edit is never a surprise.
public enum AdminEnvironment: String, Codable, Sendable, CaseIterable {
    case production
    case staging
    case emulator

    public var displayName: String {
        switch self {
        case .production: "Production"
        case .staging: "Staging"
        case .emulator: "Emulator"
        }
    }

    /// Writes against live data need typed confirmation and re-auth; the emulator does not.
    public var requiresStrictConfirmation: Bool {
        self == .production
    }

    /// Host for `Firestore.firestore().useEmulator`; `nil` for the live backends.
    public var emulatorHost: (host: String, port: Int)? {
        self == .emulator ? ("127.0.0.1", 8080) : nil
    }
}
