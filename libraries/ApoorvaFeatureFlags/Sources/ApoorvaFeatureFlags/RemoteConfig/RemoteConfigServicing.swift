//
//  RemoteConfigServicing.swift
//  ApoorvaFeatureFlags
//

import Foundation

/// A single Remote Config default value. Kept as a closed, `Sendable` type (not `Any`) so the
/// abstraction below never leaks a concrete provider's SDK types to call sites.
enum FeatureFlagValue: Sendable {
    case bool(Bool)
    case string(String)
    case number(Double)
    /// JSON-encoded bytes, for object-shaped values (e.g. a version gate).
    case json(Data)
}

extension FeatureFlagValue: Equatable {
    /// `.json` compares semantically, not byte-for-byte: `JSONSerialization` doesn't guarantee key
    /// order, so two independently-encoded blobs for the same object would otherwise never compare
    /// equal — leaving a field's override stuck even after setting it back to the live value.
    static func == (lhs: FeatureFlagValue, rhs: FeatureFlagValue) -> Bool {
        switch (lhs, rhs) {
        case (.bool(let l), .bool(let r)): return l == r
        case (.string(let l), .string(let r)): return l == r
        case (.number(let l), .number(let r)): return l == r
        case (.json(let l), .json(let r)):
            guard let lDict = (try? JSONSerialization.jsonObject(with: l)) as? NSDictionary,
                  let rDict = (try? JSONSerialization.jsonObject(with: r)) as? NSDictionary else {
                return l == r
            }
            return lDict == rDict
        default:
            return false
        }
    }
}

/// Provider-agnostic remote config: swap the conformer, not the call sites.
protocol RemoteConfigServicing: Sendable {
    func fetchAndActivate() async throws
    func boolValue(forKey key: String) -> Bool
    func stringValue(forKey key: String) -> String?
    func numberValue(forKey key: String) -> Double?
    func jsonValue<T: Decodable>(forKey key: String, as type: T.Type) -> T?
    /// True only when the current value was served by the provider, not a compiled default.
    func isRemoteValue(forKey key: String) -> Bool
    func setDefaults(_ defaults: [String: FeatureFlagValue])
}
