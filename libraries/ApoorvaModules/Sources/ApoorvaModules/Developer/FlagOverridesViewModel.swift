//
//  FlagOverridesViewModel.swift
//  ApoorvaModules
//

import Foundation
import SkipFuse
import Observation
import ApoorvaFeatureFlags
import ApoorvaEnvironment

/// One row of the catalogue-driven Remote Config list in Developer Settings: the live remote
/// value, plus the local override if one is set. An object-kind flag (a group) shows/accepts its
/// whole config as one JSON blob — same editing model as the Firebase console itself.
public struct RemoteConfigRowDisplay: Identifiable, Sendable {
    public let id: String
    public let title: String
    public let kind: RemoteConfigValueKind
    public let remoteDisplayValue: String
    /// False when Firebase has no value for the key and the compiled default is showing.
    public let isFromRemote: Bool
    public let overrideValue: String?
    public var isOverridden: Bool { overrideValue != nil }
    public var effectiveDisplayValue: String { overrideValue ?? remoteDisplayValue }
}

/// Backs `FlagOverridesView`: local overrides of the existing Remote Config catalogue keys. One row
/// per flag — there's no per-field expansion, since a group is a single flag.
@MainActor @Observable
public class FlagOverridesViewModel {
    private let tools: DeveloperToolsProtocol
    private let remoteConfigService: RemoteConfigServicing
    /// Called after anything that can change an effective flag value, so the app can re-evaluate (e.g. force update).
    private let onChange: () -> Void

    public var errorMessage: String?
    public var remoteConfigOverrides: [String: String]

    public init(tools: DeveloperToolsProtocol, remoteConfigService: RemoteConfigServicing,
                onChange: @escaping () -> Void = {}) {
        self.tools = tools
        self.remoteConfigService = remoteConfigService
        self.onChange = onChange
        // Overrides may only target keys that exist; drop any invented keys persisted by older builds.
        for key in tools.remoteConfigOverrides.keys where !Self.isKnownRemoteConfigKey(key) {
            tools.setRemoteConfigOverride(key, value: nil)
        }
        self.remoteConfigOverrides = tools.remoteConfigOverrides
    }

    private static func isKnownRemoteConfigKey(_ key: String) -> Bool {
        RemoteConfigCatalog.allGroups.contains { $0.key == key }
    }

    /// One row per catalogue flag.
    public var remoteConfigRows: [RemoteConfigRowDisplay] {
        RemoteConfigCatalog.allGroups.map { flag in
            RemoteConfigRowDisplay(id: flag.key, title: flag.title, kind: flag.kind,
                                   remoteDisplayValue: Self.displayString(flag.liveValue(from: remoteConfigService)),
                                   isFromRemote: remoteConfigService.isRemoteValue(forKey: flag.key),
                                   overrideValue: overrideDisplayValue(for: flag))
        }
    }

    private static func displayString(_ value: RemoteConfigValue) -> String {
        switch value {
        case .bool(let value): return value ? "On" : "Off"
        case .string(let value): return value
        case .number(let value): return formatted(value)
        case .objectJSON(let data): return String(data: data, encoding: .utf8) ?? "{}"
        }
    }

    private static func formatted(_ number: Double) -> String {
        number == number.rounded() ? String(Int(number)) : String(number)
    }

    /// Parses a raw override string (stored in the same format `RemoteConfigServicing`'s typed
    /// getters expect, e.g. `Bool(string:)`-parseable) into a comparable `RemoteConfigValue`.
    private static func parsedValue(_ raw: String, kind: RemoteConfigValueKind) -> RemoteConfigValue? {
        switch kind {
        case .bool: return Bool(raw).map { .bool($0) }
        case .string: return .string(raw)
        case .number: return Double(raw).map { .number($0) }
        case .object: return .objectJSON(Data(raw.utf8))
        }
    }

    private static func valuesEqual(_ lhs: RemoteConfigValue, _ rhs: RemoteConfigValue) -> Bool {
        switch (lhs, rhs) {
        case (.bool(let a), .bool(let b)): return a == b
        case (.string(let a), .string(let b)): return a == b
        case (.number(let a), .number(let b)): return a == b
        case (.objectJSON(let a), .objectJSON(let b)): return a == b
        default: return false
        }
    }

    /// The override display string for one row, only when it differs (by typed value, not raw
    /// string) from the live remote/default baseline.
    private func overrideDisplayValue(for flag: any AnyFeatureFlag) -> String? {
        guard let raw = remoteConfigOverrides[flag.key], let parsed = Self.parsedValue(raw, kind: flag.kind),
              !Self.valuesEqual(parsed, flag.liveValue(from: remoteConfigService)) else { return nil }
        return Self.displayString(parsed)
    }

    /// Setting a value equal to what Firebase (or the compiled default) already serves clears the override.
    public func setRemoteConfigOverride(_ key: String, value: String?) {
        guard let flag = RemoteConfigCatalog.allGroups.first(where: { $0.key == key }) else { return }
        let stored = value.flatMap { raw -> String? in
            guard let parsed = Self.parsedValue(raw, kind: flag.kind) else { return raw }
            return Self.valuesEqual(parsed, flag.liveValue(from: remoteConfigService)) ? nil : raw
        }
        tools.setRemoteConfigOverride(key, value: stored)
        remoteConfigOverrides = tools.remoteConfigOverrides
        onChange()
    }

    /// Validates `rawValue` against `row.kind` before storing it as the override, in the raw format
    /// `RemoteConfigServicing`'s typed getters expect. Returns `false` (and makes no change) when the
    /// text doesn't parse for that kind.
    @discardableResult
    public func setRemoteConfigOverride(for row: RemoteConfigRowDisplay, rawValue: String) -> Bool {
        switch row.kind {
        case .bool:
            guard let bool = Bool(rawValue) else { return false }
            setRemoteConfigOverride(row.id, value: bool ? "true" : "false")
        case .string:
            setRemoteConfigOverride(row.id, value: rawValue)
        case .number:
            guard Double(rawValue) != nil else { return false }
            setRemoteConfigOverride(row.id, value: rawValue)
        case .object:
            guard let data = rawValue.data(using: .utf8),
                  (try? JSONSerialization.jsonObject(with: data)) is [String: Any] else { return false }
            setRemoteConfigOverride(row.id, value: rawValue)
        }
        return true
    }

    public func resetRemoteConfigOverrides() {
        tools.clearRemoteConfigOverrides()
        remoteConfigOverrides = [:]
        onChange()
    }

    public func fetchRemoteConfigNow() async {
        do {
            try await remoteConfigService.fetchAndActivate()
            onChange()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
