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
/// value, plus the local override if one is set.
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

/// Backs `FlagOverridesView`: local overrides of the existing Remote Config catalogue keys.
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

    /// A key is known when it's an actual Remote Config parameter the current code reads/writes —
    /// every group/scalar flag's own key. A grouped flag's old pre-migration leaf key is no longer a
    /// valid storage location and is dropped as an "invented key persisted by an older build".
    private static func isKnownRemoteConfigKey(_ key: String) -> Bool {
        RemoteConfigCatalog.allGroups.contains { $0.key == key }
    }

    /// One row per leaf field for an object-kind flag, one row for a scalar flag — same UX as before grouping.
    public var remoteConfigRows: [RemoteConfigRowDisplay] {
        RemoteConfigCatalog.allGroups.flatMap { flag -> [RemoteConfigRowDisplay] in
            switch flag.kind {
            case .object:
                return flag.objectLeafFields.map { leaf in
                    RemoteConfigRowDisplay(
                        id: leaf.key, title: leaf.title, kind: .bool,
                        remoteDisplayValue: AppConfig.resolveBool(leaf, from: remoteConfigService) ? "On" : "Off",
                        isFromRemote: remoteConfigService.isRemoteValue(forKey: flag.key),
                        overrideValue: overrideDisplayValue(for: leaf))
                }
            case .bool, .string, .number:
                return [RemoteConfigRowDisplay(
                    id: flag.key, title: flag.title, kind: flag.kind,
                    remoteDisplayValue: Self.displayValue(forRemote: flag, service: remoteConfigService),
                    isFromRemote: remoteConfigService.isRemoteValue(forKey: flag.key),
                    overrideValue: overrideDisplayValue(for: flag))]
            }
        }
    }

    private static func displayValue(forRemote flag: any AnyFeatureFlag, service: RemoteConfigServicing) -> String {
        switch flag.compiledValue {
        case .bool: return service.boolValue(forKey: flag.key) ? "On" : "Off" // unreachable: no top-level flag has kind .bool today
        case .string(let compiledDefault): return service.stringValue(forKey: flag.key) ?? compiledDefault
        case .number(let compiledDefault): return formatted(service.numberValue(forKey: flag.key) ?? compiledDefault)
        case .objectJSON: return "" // unreachable: object-kind flags are expanded into per-leaf rows above
        }
    }

    /// The override display string for a scalar flag's row, only when it differs from the live
    /// remote/default baseline.
    private func overrideDisplayValue(for flag: any AnyFeatureFlag) -> String? {
        guard let raw = remoteConfigOverrides[flag.key] else { return nil }
        return Self.displayValue(forOverrideRaw: raw, kind: flag.kind)
    }

    /// The override display string for one leaf row: that field's value in the shared group blob —
    /// but only when it actually differs from the live remote/default baseline. Overriding one
    /// field pins the *whole* group's snapshot into storage (Remote Config overrides a parameter's
    /// value atomically), so an untouched sibling is still present in the blob at its unchanged
    /// value; comparing against the baseline is what distinguishes "actually overridden" from
    /// "merely carried along in the snapshot".
    private func overrideDisplayValue(for leaf: FeatureFlag<Bool>) -> String? {
        guard let group = leaf.groupKey, let field = leaf.jsonFieldName else { return nil }
        let overridden = decodedGroupOverride(group: group)
        guard let storedValue = overridden[field],
              storedValue != AppConfig.resolveBool(leaf, from: remoteConfigService) else { return nil }
        return storedValue ? "On" : "Off"
    }

    /// Decodes the group's stored override blob, or `[:]` if there isn't one (or it's unparsable).
    private func decodedGroupOverride(group: String) -> [String: Bool] {
        guard let raw = remoteConfigOverrides[group], let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([String: Bool].self, from: data) else { return [:] }
        return decoded
    }

    private static func displayValue(forOverrideRaw raw: String, kind: RemoteConfigValueKind) -> String {
        switch kind {
        case .bool: return (Bool(raw) ?? false) ? "On" : "Off"
        case .string, .number: return raw
        case .object: return raw
        }
    }

    private static func formatted(_ number: Double) -> String {
        number == number.rounded() ? String(Int(number)) : String(number)
    }

    /// Setting a value equal to what Firebase (or the compiled default) already serves clears the override.
    public func setRemoteConfigOverride(_ key: String, value: String?) {
        if let flag = RemoteConfigCatalog.allGroups.first(where: { $0.key == key }), flag.kind != .object {
            let stored = value.flatMap { matchesRemote(flag, $0) ? nil : $0 }
            tools.setRemoteConfigOverride(key, value: stored)
            remoteConfigOverrides = tools.remoteConfigOverrides
            onChange()
            return
        }
        guard let leaf = RemoteConfigCatalog.allLeaves.first(where: { $0.key == key }) else { return }
        setGroupFieldOverride(leaf: leaf, rawValue: value)
    }

    /// Remote Config groups are read/overridden as one JSON object, so overriding one field
    /// necessarily carries its siblings' current values along — overriding one field in a group
    /// pins the whole group's snapshot until that field is cleared or all overrides are reset.
    /// (`overrideDisplayValue` is what keeps an untouched sibling from *showing* as overridden.)
    private func setGroupFieldOverride(leaf: FeatureFlag<Bool>, rawValue: String?) {
        guard let group = leaf.groupKey, let field = leaf.jsonFieldName else { return }
        var merged = effectiveGroupValues(groupKey: group)
        if let rawValue, let newBool = Bool(rawValue) {
            merged[field] = newBool
        } else {
            // Clear: reset just this field to its remote/default value, keep siblings' overrides.
            merged[field] = AppConfig.resolveBool(leaf, from: remoteConfigService)
        }
        storeGroupOverride(groupKey: group, values: merged)
    }

    /// Current effective (override-if-set, else remote, else compiled default) value for every
    /// sibling field in the group named `groupKey`.
    private func effectiveGroupValues(groupKey: String) -> [String: Bool] {
        guard let group = RemoteConfigCatalog.allGroups.first(where: { $0.key == groupKey }) else { return [:] }
        let overridden = decodedGroupOverride(group: groupKey)
        return Dictionary(uniqueKeysWithValues: group.objectLeafFields.compactMap { sibling -> (String, Bool)? in
            guard let field = sibling.jsonFieldName else { return nil }
            return (field, overridden[field] ?? AppConfig.resolveBool(sibling, from: remoteConfigService))
        })
    }

    /// Stores the merged blob, or clears the override entirely if it now matches the no-override
    /// baseline for every field in the group.
    private func storeGroupOverride(groupKey: String, values: [String: Bool]) {
        guard let group = RemoteConfigCatalog.allGroups.first(where: { $0.key == groupKey }) else { return }
        let baseline = Dictionary(uniqueKeysWithValues: group.objectLeafFields.compactMap { sibling -> (String, Bool)? in
            guard let field = sibling.jsonFieldName else { return nil }
            return (field, AppConfig.resolveBool(sibling, from: remoteConfigService))
        })
        let stored: String? = values == baseline ? nil : encodeJSON(values)
        tools.setRemoteConfigOverride(groupKey, value: stored)
        remoteConfigOverrides = tools.remoteConfigOverrides
        onChange()
    }

    private func encodeJSON(_ values: [String: Bool]) -> String? {
        guard let data = try? JSONEncoder().encode(values), let json = String(data: data, encoding: .utf8) else { return nil }
        return json
    }

    private func matchesRemote(_ flag: any AnyFeatureFlag, _ raw: String) -> Bool {
        switch flag.compiledValue {
        case .bool: return Bool(raw) == remoteConfigService.boolValue(forKey: flag.key) // unreachable: no top-level flag has kind .bool today
        case .string(let compiledDefault):
            return raw == (remoteConfigService.stringValue(forKey: flag.key) ?? compiledDefault)
        case .number(let compiledDefault):
            return Double(raw) == (remoteConfigService.numberValue(forKey: flag.key) ?? compiledDefault)
        case .objectJSON:
            return false
        }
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
            return false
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
