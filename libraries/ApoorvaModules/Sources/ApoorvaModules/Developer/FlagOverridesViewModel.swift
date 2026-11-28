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
        RemoteConfigCatalog.entries.contains { $0.key == key }
    }

    /// One row per catalogue flag.
    public var remoteConfigRows: [RemoteConfigRowDisplay] {
        RemoteConfigCatalog.entries.map { entry in
            RemoteConfigRowDisplay(id: entry.key, title: entry.title, kind: entry.kind,
                                   remoteDisplayValue: Self.liveDisplayValue(entry, service: remoteConfigService),
                                   isFromRemote: remoteConfigService.isRemoteValue(forKey: entry.key),
                                   overrideValue: overrideDisplayValue(for: entry))
        }
    }

    /// The live value for one entry, read directly by kind — for `.object` this is the raw JSON
    /// text (`stringValue` works for any Remote Config value type, same as the Firebase console).
    private static func liveDisplayValue(_ entry: RemoteConfigCatalog.Entry, service: RemoteConfigServicing) -> String {
        switch entry.kind {
        case .bool: return service.boolValue(forKey: entry.key) ? "On" : "Off"
        case .string: return service.stringValue(forKey: entry.key) ?? ""
        case .number: return service.numberValue(forKey: entry.key).map(formatted) ?? ""
        case .object: return service.stringValue(forKey: entry.key) ?? "{}"
        }
    }

    private static func formatted(_ number: Double) -> String {
        number == number.rounded() ? String(Int(number)) : String(number)
    }

    /// An override is stored in the same raw format `RemoteConfigServicing`'s typed getters (and
    /// `DebugRemoteConfigOverrideService`) expect — e.g. `Bool(string:)`-parseable for `.bool` — so
    /// "is this override redundant" compares the *parsed* value, not the display string.
    private static func isRedundant(_ raw: String, entry: RemoteConfigCatalog.Entry, service: RemoteConfigServicing) -> Bool {
        switch entry.kind {
        case .bool: return Bool(raw) == service.boolValue(forKey: entry.key)
        case .string: return raw == (service.stringValue(forKey: entry.key) ?? "")
        case .number: return Double(raw) == service.numberValue(forKey: entry.key)
        case .object: return raw == (service.stringValue(forKey: entry.key) ?? "{}")
        }
    }

    /// The override display string for one row, only when it differs from the live remote/default baseline.
    private func overrideDisplayValue(for entry: RemoteConfigCatalog.Entry) -> String? {
        guard let raw = remoteConfigOverrides[entry.key],
              !Self.isRedundant(raw, entry: entry, service: remoteConfigService) else { return nil }
        return entry.kind == .bool ? ((Bool(raw) ?? false) ? "On" : "Off") : raw
    }

    /// Setting a value equal to what Firebase (or the compiled default) already serves clears the override.
    public func setRemoteConfigOverride(_ key: String, value: String?) {
        guard let entry = RemoteConfigCatalog.entries.first(where: { $0.key == key }) else { return }
        let stored = value.flatMap { Self.isRedundant($0, entry: entry, service: remoteConfigService) ? nil : $0 }
        tools.setRemoteConfigOverride(key, value: stored)
        remoteConfigOverrides = tools.remoteConfigOverrides
        onChange()
    }

    /// Validates `rawValue` against `row.kind` before storing it as the override.
    /// Returns `false` (and makes no change) when the text doesn't parse for that kind.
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
