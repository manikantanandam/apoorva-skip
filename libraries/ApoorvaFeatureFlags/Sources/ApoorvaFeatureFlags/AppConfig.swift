//
//  AppConfig.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// The one typed read path for app-level Remote Config. Keyed by `FeatureFlagLeaf` for bool fields
/// and `FeatureFlag` for scalar flags, so callers never touch raw keys or repeat the compiled-default
/// fallback. Built once by the app container.
public final class AppConfig: Sendable {
    private let service: RemoteConfigServicing

    public init(service: RemoteConfigServicing) {
        self.service = service
    }

    /// The app-layer (Remote Config only, before org/store/role) value for one leaf field.
    public func bool(_ leaf: FeatureFlagLeaf) -> Bool {
        Self.resolveBool(leaf, from: service)
    }

    /// Shared with `FlagOverridesViewModel` so the group-decode logic isn't duplicated: a leaf's
    /// group is read as one JSON object (see `FeatureFlag.objectLeafFields`), and the leaf's own
    /// field is pulled out of it.
    public static func resolveBool(_ leaf: FeatureFlagLeaf, from service: RemoteConfigServicing) -> Bool {
        let values = service.jsonValue(forKey: leaf.group.key, as: [String: Bool].self) ?? [:]
        return values[leaf.field.jsonFieldName] ?? leaf.field.defaultValue
    }

    /// The app-layer decoded object for a whole group, before org/store/role per-field overrides.
    public func object<V: RemoteConfigObjectValue>(_ flag: FeatureFlag, as type: V.Type) -> V {
        service.jsonValue(forKey: flag.key, as: V.self) ?? V.compiledDefault
    }

    public func string(_ flag: FeatureFlag) -> String {
        assert(flag.kind == .string)
        guard case .string(let compiledDefault) = flag.value else { return "" }
        return service.stringValue(forKey: flag.key) ?? compiledDefault
    }

    public func number(_ flag: FeatureFlag) -> Double {
        assert(flag.kind == .number)
        guard case .number(let compiledDefault) = flag.value else { return 0 }
        return service.numberValue(forKey: flag.key) ?? compiledDefault
    }

    /// Minimum supported app version; below it the app shows the force-update screen.
    public var minAppVersion: String { string(.minAppVersion) }

    public func fetchAndActivate() async throws {
        try await service.fetchAndActivate()
    }
}
