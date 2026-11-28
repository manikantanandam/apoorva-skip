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

    /// The decoded config for a whole group — `JSONDecoder`-decoded straight into whatever `Value`
    /// type the caller's `FeatureFlag` declares, falling back to `flag.defaultValue` if there's no
    /// remote value yet or it fails to decode.
    public func object<V: Decodable>(_ flag: FeatureFlag<V>) -> V {
        service.jsonValue(forKey: flag.key, as: V.self) ?? flag.defaultValue
    }

    public func string(_ flag: FeatureFlag<String>) -> String {
        service.stringValue(forKey: flag.key) ?? flag.defaultValue
    }

    public func number(_ flag: FeatureFlag<Double>) -> Double {
        service.numberValue(forKey: flag.key) ?? flag.defaultValue
    }

    /// Minimum supported app version; below it the app shows the force-update screen.
    public var minAppVersion: String { string(FeatureFlags.minAppVersion) }

    public func fetchAndActivate() async throws {
        try await service.fetchAndActivate()
    }
}
