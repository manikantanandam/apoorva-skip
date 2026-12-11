//
//  AdminEnvironment.swift
//  ApoorvaAdminCore
//

import Foundation
@_exported import ApoorvaEnvironment

/// Which Firebase project the console is pointed at: the same debug/production pair the iOS app uses
/// (`AppEnvironment`, each with its own bundled plist). Always shown in the UI so a prod edit is never a surprise.
public typealias AdminEnvironment = AppEnvironment

public extension AppEnvironment {
    /// Writes against live data need typed confirmation, and the console starts read-only.
    var requiresStrictConfirmation: Bool {
        self == .production
    }
}

/// Remembers the chosen environment across launches. Unlike the iOS app's `EnvironmentStore` it works in release
/// builds too (the console is an internal tool), and a first launch lands on debug, never production.
public struct AdminEnvironmentStore: @unchecked Sendable {
    private let defaults: UserDefaults
    private let key = "apoorva.admin.environment"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var current: AdminEnvironment {
        get { defaults.string(forKey: key).flatMap(AdminEnvironment.init(rawValue:)) ?? .debug }
        nonmutating set { defaults.set(newValue.rawValue, forKey: key) }
    }
}
