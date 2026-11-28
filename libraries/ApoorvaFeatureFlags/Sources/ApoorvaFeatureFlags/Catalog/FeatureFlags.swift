//
//  FeatureFlags.swift
//  ApoorvaFeatureFlags
//

import Foundation

public enum FlagSource: String, Sendable, Equatable {
    case compiled, app, org, store, role
}

public struct FlagResolution: Sendable, Equatable {
    public let isOn: Bool
    public let source: FlagSource
}

/// Pure resolution for one bool field. Start from the app value (or compiled default), and each
/// lower level (org → store → role) may only turn it *off*, never back on — except where the app
/// default is off, in which case the org may opt in (e.g. `billing.warranty`). Used internally by
/// `AppSession` to apply org/store/role precedence per field of a group's config object — never
/// exposed as a public per-field flag.
public enum FlagResolver {
    public static func resolve(leafKey: String,
                               isAppOnly: Bool,
                               compiledDefault: Bool,
                               app: [String: Bool] = [:],
                               org: [String: Bool] = [:],
                               store: [String: Bool] = [:],
                               role: [String: Bool] = [:]) -> FlagResolution {
        var value = compiledDefault
        var source = FlagSource.compiled
        if let appValue = app[leafKey] {
            value = appValue
            source = .app
        }
        guard !isAppOnly else { return FlagResolution(isOn: value, source: source) }

        if let orgValue = org[leafKey], orgValue != value {
            // Orgs can switch off anything. They can switch on an opt-in feature only when the platform left it unset.
            if !orgValue || (!compiledDefault && app[leafKey] == nil) {
                value = orgValue
                source = .org
            }
        }
        for (level, values) in [(FlagSource.store, store), (.role, role)] {
            if values[leafKey] == false && value {
                value = false
                source = level
            }
        }
        return FlagResolution(isOn: value, source: source)
    }
}
