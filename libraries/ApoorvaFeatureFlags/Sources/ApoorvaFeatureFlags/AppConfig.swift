//
//  AppConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The one typed read path for app-level Remote Config. Keyed by `FeatureFlag<Value>`, so callers
/// never touch raw keys or repeat the compiled-default fallback. Built once by the app container.
public final class AppConfig: Sendable {
    private let service: RemoteConfigServicing

    public init(service: RemoteConfigServicing) {
        self.service = service
    }

    /// The app-layer (Remote Config only, before org/store/role) value for one leaf field.
    public func bool(_ leaf: FeatureFlag<Bool>) -> Bool {
        Self.resolveBool(leaf, from: service)
    }

    /// Shared with `FlagOverridesViewModel` so the group-decode logic isn't duplicated: a leaf's
    /// group is read as one JSON object (`leaf.groupKey`), and the leaf's own field (`leaf.jsonFieldName`)
    /// is pulled out of it.
    public static func resolveBool(_ leaf: FeatureFlag<Bool>, from service: RemoteConfigServicing) -> Bool {
        guard let group = leaf.groupKey, let field = leaf.jsonFieldName else {
            return service.boolValue(forKey: leaf.key)
        }
        let values = service.jsonValue(forKey: group, as: [String: Bool].self) ?? [:]
        return values[field] ?? leaf.defaultValue
    }

    /// The app-layer decoded object for a whole group, before org/store/role per-field overrides.
    public func object<V: RemoteConfigObjectValue>(_ flag: FeatureFlag<V>) -> V {
        service.jsonValue(forKey: flag.key, as: V.self) ?? V.compiledDefault
    }

    public func string(_ flag: FeatureFlag<String>) -> String {
        service.stringValue(forKey: flag.key) ?? flag.defaultValue
    }

    public func number(_ flag: FeatureFlag<Double>) -> Double {
        service.numberValue(forKey: flag.key) ?? flag.defaultValue
    }

    /// Minimum supported app version; below it the app shows the force-update screen.
    public var minAppVersion: String { string(.minAppVersion) }

    public func fetchAndActivate() async throws {
        try await service.fetchAndActivate()
    }
}
