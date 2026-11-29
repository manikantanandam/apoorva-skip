//
//  FlagOverridesViewModel.swift
//  ApoorvaFeatureFlags
//

import Foundation
import SkipFuse
import Observation

/// One row of the catalogue-driven Remote Config list in Developer Settings: the live remote
/// value, plus the local override if one is set. An object-kind flag (a group) shows/accepts its
/// whole config as one JSON blob — same editing model as the Firebase console itself.
public struct RemoteConfigRowDisplay: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let kind: FeatureFlagValueKind
    public let remoteDisplayValue: String
    /// False when Firebase has no value for the key and the compiled default is showing.
    public let isFromRemote: Bool
    public let overrideValue: String?
    public var isOverridden: Bool { overrideValue != nil }
    public var effectiveDisplayValue: String { overrideValue ?? remoteDisplayValue }
}

/// Backs `FlagOverridesView`: local overrides of the existing Remote Config catalogue keys. One row
/// per flag — there's no per-field expansion, since a group is a single flag. All resolution,
/// caching and override persistence live in `FeatureFlagProvider` itself; this view model only
/// formats its `allFlags` for display and parses raw text back into a `FeatureFlagValue`.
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
            RemoteConfigRowDisplay(
                id: resolved.key, title: resolved.title, kind: resolved.kind,
                remoteDisplayValue: Self.displayString(resolved.liveValue),
                isFromRemote: resolved.isFromRemote,
                overrideValue: resolved.overrideValue.map(Self.displayString)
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
