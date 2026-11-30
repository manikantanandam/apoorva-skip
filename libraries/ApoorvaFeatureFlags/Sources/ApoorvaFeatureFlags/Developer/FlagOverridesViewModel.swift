//
//  FlagOverridesViewModel.swift
//  ApoorvaFeatureFlags
//

import Foundation
import SkipFuse
import Observation

/// One field inside an object-kind row's JSON blob — editable by value only, never by key.
public struct RemoteConfigFieldDisplay: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let isBool: Bool
    public let displayValue: String
}

/// One row of the catalogue-driven Remote Config list in Developer Settings: the live remote
/// value, plus the local override if one is set. An object-kind flag (a group) is a single Remote
/// Config parameter, but each of its JSON fields gets its own row in `fields` — a bool field edits
/// via a toggle, anything else via a text field; the field's key is never editable, only its value.
public struct RemoteConfigRowDisplay: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let kind: FeatureFlagValueKind
    public let remoteDisplayValue: String
    /// False when Firebase has no value for the key and the compiled default is showing.
    public let isFromRemote: Bool
    public let overrideValue: String?
    /// Populated only for `.object`-kind rows — see type doc.
    public let fields: [RemoteConfigFieldDisplay]
    public var isOverridden: Bool { overrideValue != nil }
    public var effectiveDisplayValue: String { overrideValue ?? remoteDisplayValue }
}

/// Backs `FlagOverridesView`: local overrides of the existing Remote Config catalogue keys. One row
/// per flag; an object-kind row additionally decomposes into one `RemoteConfigFieldDisplay` per JSON
/// field for per-field editing. All resolution, caching and override persistence live in
/// `FeatureFlagProvider` itself — overriding one field still snapshots and stores the whole group's
/// JSON blob (Remote Config overrides are atomic per parameter, there's no partial-object override).
@MainActor @Observable
public class FlagOverridesViewModel {
    private let featureFlagProvider: FeatureFlagProvider
    /// Called after anything that can change an effective flag value, so the app can re-evaluate (e.g. force update).
    private let onChange: () -> Void

    public var errorMessage: String?

    public init(featureFlagProvider: FeatureFlagProvider, onChange: @escaping () -> Void = {}) {
        self.featureFlagProvider = featureFlagProvider
        self.onChange = onChange
    }

    /// One row per catalogue flag.
    public var remoteConfigRows: [RemoteConfigRowDisplay] {
        featureFlagProvider.allFlags.map { resolved in
            let overrideText = resolved.overrideValue.map(Self.displayString)
            return RemoteConfigRowDisplay(
                id: resolved.key, title: resolved.title, kind: resolved.kind,
                remoteDisplayValue: Self.displayString(resolved.liveValue),
                isFromRemote: resolved.isFromRemote,
                overrideValue: overrideText,
                fields: resolved.kind == .object ? Self.fields(forJSONText: overrideText ?? Self.displayString(resolved.liveValue)) : []
            )
        }
    }

    private static func displayString(_ value: FeatureFlagValue) -> String {
        switch value {
        case .bool(let value): return value ? "On" : "Off"
        case .string(let value): return value
        case .number(let value): return value == value.rounded() ? String(Int(value)) : String(value)
        case .json(let data): return String(data: data, encoding: .utf8) ?? "{}"
        }
    }

    /// Decodes an object-kind row's current JSON text into one display entry per field, sorted by
    /// key for a stable, deterministic order (plain `[String: Any]` has none of its own).
    private static func fields(forJSONText text: String) -> [RemoteConfigFieldDisplay] {
        guard let data = text.data(using: .utf8),
              let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return [] }
        return object.keys.sorted().map { key in
            let value = object[key]
            if let bool = value as? Bool {
                return RemoteConfigFieldDisplay(id: key, title: Self.titleized(key), isBool: true, displayValue: bool ? "On" : "Off")
            }
            return RemoteConfigFieldDisplay(id: key, title: Self.titleized(key), isBool: false, displayValue: "\(value ?? "")")
        }
    }

    private static func titleized(_ key: String) -> String {
        key.replacingOccurrences(of: "_", with: " ").capitalized
    }

    /// Pretty-prints an object-kind row's JSON text for the detail screen; falls back to the raw
    /// text if it doesn't parse.
    static func prettyJSON(_ text: String) -> String {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data),
              let prettyData = try? JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys]),
              let pretty = String(data: prettyData, encoding: .utf8) else { return text }
        return pretty
    }

    /// Parses `raw` against `kind`. `nil` means the text doesn't parse for that kind.
    private static func parsed(_ raw: String, kind: FeatureFlagValueKind) -> FeatureFlagValue? {
        switch kind {
        case .bool:
            guard let value = Bool(raw) else { return nil }
            return .bool(value)
        case .string:
            return .string(raw)
        case .number:
            guard let value = Double(raw) else { return nil }
            return .number(value)
        case .object:
            guard let data = raw.data(using: .utf8),
                  (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return nil }
            return .json(data)
        }
    }

    /// Setting a value equal to what Firebase (or the compiled default) already serves clears the override.
    public func setRemoteConfigOverride(_ key: String, value: String?) {
        guard let row = remoteConfigRows.first(where: { $0.id == key }) else { return }
        let parsedValue = value.flatMap { Self.parsed($0, kind: row.kind) }
        featureFlagProvider.setOverride(key, value: parsedValue)
        onChange()
    }

    /// Validates `rawValue` against `row.kind` before storing it as the override.
    /// Returns `false` (and makes no change) when the text doesn't parse for that kind.
    @discardableResult
    public func setRemoteConfigOverride(for row: RemoteConfigRowDisplay, rawValue: String) -> Bool {
        guard let parsedValue = Self.parsed(rawValue, kind: row.kind) else { return false }
        featureFlagProvider.setOverride(row.id, value: parsedValue)
        onChange()
        return true
    }

    /// Sets one field's bool value inside an object-kind row, leaving every other field as-is.
    public func setBoolField(for row: RemoteConfigRowDisplay, fieldKey: String, value: Bool) {
        guard var object = Self.jsonObject(for: row) else { return }
        object[fieldKey] = value
        Self.storeJSONObject(object, for: row, featureFlagProvider: featureFlagProvider)
        onChange()
    }

    /// Sets one non-bool field's value (string or number, matching its current shape) inside an
    /// object-kind row, leaving every other field as-is. Returns `false` (no change) if `rawValue`
    /// doesn't parse as a number when the field is currently numeric.
    @discardableResult
    public func setTextField(for row: RemoteConfigRowDisplay, fieldKey: String, rawValue: String) -> Bool {
        guard var object = Self.jsonObject(for: row) else { return false }
        if object[fieldKey] is Double || object[fieldKey] is Int {
            guard let number = Double(rawValue) else { return false }
            object[fieldKey] = number
        } else {
            object[fieldKey] = rawValue
        }
        Self.storeJSONObject(object, for: row, featureFlagProvider: featureFlagProvider)
        onChange()
        return true
    }

    private static func jsonObject(for row: RemoteConfigRowDisplay) -> [String: Any]? {
        let text = row.overrideValue ?? row.remoteDisplayValue
        guard let data = text.data(using: .utf8) else { return nil }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func storeJSONObject(_ object: [String: Any], for row: RemoteConfigRowDisplay, featureFlagProvider: FeatureFlagProvider) {
        guard let data = try? JSONSerialization.data(withJSONObject: object) else { return }
        featureFlagProvider.setOverride(row.id, value: .json(data))
    }

    public func resetRemoteConfigOverrides() {
        featureFlagProvider.clearOverrides()
        onChange()
    }

    public func fetchRemoteConfigNow() async {
        do {
            try await featureFlagProvider.fetchAndActivate()
            onChange()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
