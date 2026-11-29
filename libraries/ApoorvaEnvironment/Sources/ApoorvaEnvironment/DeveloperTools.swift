//
//  DeveloperTools.swift
//  ApoorvaUtilities
//

import Foundation

/// Local-only developer overrides. Never synced; callers gate access to debug builds / `developer` claim.
public protocol DeveloperToolsProtocol: Sendable {
    var isOfflineSimulated: Bool { get set }
    var showsScreenIdentifiers: Bool { get set }
}

public final class DeveloperTools: DeveloperToolsProtocol, @unchecked Sendable {
    private let defaults: UserDefaults
    private let offlineKey = "apoorva.dev.offline"
    private let screenIdKey = "apoorva.dev.screenIds"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public var isOfflineSimulated: Bool {
        get { defaults.bool(forKey: offlineKey) }
        set { defaults.set(newValue, forKey: offlineKey) }
    }

    public var showsScreenIdentifiers: Bool {
        get { defaults.bool(forKey: screenIdKey) }
        set { defaults.set(newValue, forKey: screenIdKey) }
    }
}
