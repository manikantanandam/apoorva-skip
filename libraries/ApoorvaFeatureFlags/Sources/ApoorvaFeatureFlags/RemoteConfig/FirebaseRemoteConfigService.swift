//
//  FirebaseRemoteConfigService.swift
//  ApoorvaFeatureFlags
//

import Foundation
import SkipFirebaseRemoteConfig
import ManiLogger

private let logger = AppLogger(category: .config)

/// One resolved Remote Config value, detached from the SDK's `RemoteConfigValue`.
struct RemoteConfigValueInfo: Sendable {
    let bool: Bool
    let string: String
    let number: Double
    let data: Data
    let source: RemoteConfigValueSource
}

enum RemoteConfigFetchStatus: Sendable {
    case fetchedFromRemote
    case usingPreFetchedData
    case error
}

/// Thin seam over `FirebaseRemoteConfig` so the service's logic can be tested without Firebase.
protocol RemoteConfigBackend: Sendable {
    func configure(minimumFetchInterval: TimeInterval)
    func fetchAndActivate() async throws -> RemoteConfigFetchStatus
    func value(forKey key: String) -> RemoteConfigValueInfo
    /// Keys the server returned (not compiled defaults).
    func remoteKeys() -> [String]
    func setDefaults(_ defaults: [String: NSObject])
}

public final class FirebaseRemoteConfigService: RemoteConfigServicing {

    private let backend: RemoteConfigBackend

    /// - Parameter minimumFetchInterval: seconds a fetched template is cached before the next fetch
    ///   hits the network. Firebase's default is 12 hours; pass 0 to always fetch (debug builds).
    public convenience init(minimumFetchInterval: TimeInterval = 43_200) {
        self.init(backend: FirebaseRemoteConfigBackend(), minimumFetchInterval: minimumFetchInterval)
    }

    init(backend: RemoteConfigBackend, minimumFetchInterval: TimeInterval = 43_200) {
        self.backend = backend
        backend.configure(minimumFetchInterval: minimumFetchInterval)
    }

    public func fetchAndActivate() async throws {
        logger.info("Remote Config fetch started")
        let start = Date()
        do {
            let status = try await backend.fetchAndActivate()
            logger.info("Remote Config fetch finished: status=\(Self.describe(status)) duration=\(Self.milliseconds(since: start))ms")
            logger.info(RemoteConfigLogFormatter.summary(resolvedEntries()))
        } catch {
            logger.error("Remote Config fetch failed: \(error.localizedDescription) duration=\(Self.milliseconds(since: start))ms")
            throw error
        }
    }

    func resolvedEntries() -> [RemoteConfigLogEntry] {
        var entries = RemoteConfigCatalog.entries.map { entry -> RemoteConfigLogEntry in
            let value = backend.value(forKey: entry.key)
            let text: String
            switch entry.kind {
            case .bool: text = String(value.bool)
            case .string: text = value.string
            case .number: text = String(value.number)
            case .object: text = value.string
            }
            return RemoteConfigLogEntry(key: entry.key, value: text, source: value.source)
        }
        // Raw keys Firebase returned, including any the app doesn't know (e.g. a misnamed console parameter).
        let known = Set(RemoteConfigCatalog.entries.map(\.key))
        for key in backend.remoteKeys().sorted() where !known.contains(key) {
            entries.append(RemoteConfigLogEntry(key: key, value: backend.value(forKey: key).string,
                                                source: .remote, isInCatalogue: false))
        }
        return entries
    }

    static func describe(_ status: RemoteConfigFetchStatus) -> String {
        switch status {
        case .fetchedFromRemote: return "fetchedFromRemote"
        case .usingPreFetchedData: return "usingPreFetchedData"
        case .error: return "error"
        }
    }

    private static func milliseconds(since start: Date) -> Int {
        Int(Date().timeIntervalSince(start) * 1000)
    }

    public func boolValue(forKey key: String) -> Bool {
        backend.value(forKey: key).bool
    }

    public func stringValue(forKey key: String) -> String? {
        backend.value(forKey: key).string
    }

    public func numberValue(forKey key: String) -> Double? {
        backend.value(forKey: key).number
    }

    public func jsonValue<T: Decodable>(forKey key: String, as type: T.Type) -> T? {
        try? JSONDecoder().decode(T.self, from: backend.value(forKey: key).data)
    }

    public func isRemoteValue(forKey key: String) -> Bool {
        backend.value(forKey: key).source == .remote
    }

    public func setDefaults(_ defaults: [String: RemoteConfigDefaultValue]) {
        var bridged: [String: NSObject] = [:]
        for (key, value) in defaults {
            switch value {
            case .bool(let bool): bridged[key] = bool as NSNumber
            case .string(let string): bridged[key] = string as NSString
            case .number(let number): bridged[key] = number as NSNumber
            case .json(let data): bridged[key] = data as NSData
            }
        }
        backend.setDefaults(bridged)
    }
}

// MARK: - Firebase adapter (SDK calls only, no logic)

struct FirebaseRemoteConfigBackend: RemoteConfigBackend {

    func configure(minimumFetchInterval: TimeInterval) {
        let settings = RemoteConfigSettings()
        settings.minimumFetchInterval = minimumFetchInterval
        RemoteConfig.remoteConfig().configSettings = settings
    }

    func fetchAndActivate() async throws -> RemoteConfigFetchStatus {
        switch try await RemoteConfig.remoteConfig().fetchAndActivate() {
        case .successFetchedFromRemote: return .fetchedFromRemote
        case .successUsingPreFetchedData: return .usingPreFetchedData
        case .error: return .error
        @unknown default: return .error
        }
    }

    func value(forKey key: String) -> RemoteConfigValueInfo {
        let value = RemoteConfig.remoteConfig().configValue(forKey: key)
        let source: RemoteConfigValueSource
        switch value.source {
        case .remote: source = .remote
        case .default: source = .default
        case .static: source = .static
        @unknown default: source = .static
        }
        #if os(Android)
        // Android's asBoolean()/asDouble() throw for values like "1.0.0" (Skip bridges them with try!),
        // so derive both from the string, falling back the way iOS does (false / 0).
        var string = value.stringValue
        var resolvedSource = source
        var data = value.dataValue
        // No server value: use the in-app default the way the iOS SDK does.
        if source == .static, let fallback = AndroidRemoteConfigDefaults.shared.value(forKey: key) {
            string = fallback
            resolvedSource = .default
            data = Data(fallback.utf8)
        }
        return RemoteConfigValueInfo(bool: Self.androidBool(string), string: string,
                                     number: Double(string) ?? 0, data: data, source: resolvedSource)
        #else
        return RemoteConfigValueInfo(bool: value.boolValue, string: value.stringValue,
                                     number: value.numberValue.doubleValue, data: value.dataValue, source: source)
        #endif
    }

    /// Firebase Android's truthy strings (case-insensitive); anything else is false.
    static func androidBool(_ string: String) -> Bool {
        ["1", "true", "t", "yes", "y", "on"].contains(string.lowercased())
    }

    func remoteKeys() -> [String] {
        Array(RemoteConfig.remoteConfig().allKeys(from: .remote))
    }

    func setDefaults(_ defaults: [String: NSObject]) {
        #if os(Android)
        // skip-firebase takes `[String: AnyDynamicObject]`, which can't be built from NSObject here, so the
        // defaults are kept in memory and applied in `value(forKey:)` (see docs/decisions/android-readiness.md).
        AndroidRemoteConfigDefaults.shared.set(defaults)
        #else
        RemoteConfig.remoteConfig().setDefaults(defaults)
        #endif
    }
}

#if os(Android)
/// In-app Remote Config defaults as strings, process-wide like `RemoteConfig.remoteConfig()`.
final class AndroidRemoteConfigDefaults: @unchecked Sendable {
    static let shared = AndroidRemoteConfigDefaults()

    private let lock = NSLock()
    private var values: [String: String] = [:]

    func set(_ defaults: [String: NSObject]) {
        var converted: [String: String] = [:]
        for (key, object) in defaults {
            if let string = object as? NSString {
                converted[key] = string as String
            } else if let number = object as? NSNumber {
                converted[key] = number.stringValue
            } else if let data = object as? NSData {
                converted[key] = String(data: data as Data, encoding: .utf8)
            }
        }
        lock.lock(); defer { lock.unlock() }
        values.merge(converted) { _, new in new }
    }

    func value(forKey key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return values[key]
    }
}
#endif
