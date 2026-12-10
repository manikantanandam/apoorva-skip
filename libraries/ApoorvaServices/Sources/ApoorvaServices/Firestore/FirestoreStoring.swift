//
//  FirestoreStoring.swift
//  ApoorvaServices
//

import Foundation
import SkipFirebaseCore
import SkipFirebaseFirestore
import ManiLogger

private let logger = AppLogger(category: .network)

/// Raw Firestore document: its id plus the untyped field map.
public struct StoreDocument: @unchecked Sendable {
    public let id: String
    public let data: [String: Any]

    public init(id: String, data: [String: Any]) {
        self.id = id
        self.data = data
    }
}

public extension StoreDocument {
    /// Lenient date read for legacy data: a Timestamp or Date, or a number of epoch seconds. Anything else (including
    /// the legacy string dates) is nil.
    func date(_ key: String) -> Date? {
        switch data[key] {
        case let seconds as Double: Date(timeIntervalSince1970: seconds)
        case let seconds as Int: Date(timeIntervalSince1970: TimeInterval(seconds))
        default: Self.timestampValue(of: data[key])
        }
    }

    /// A Firestore Timestamp (or Date) as a Date; nil for anything else, numbers included. For code that must tell
    /// a real timestamp from a number (the admin console's typed field view) without importing Firestore.
    static func timestampValue(of value: Any?) -> Date? {
        switch value {
        case let timestamp as Timestamp: timestamp.dateValue()
        case let date as Date: date
        default: nil
        }
    }
}

public enum StoreCondition: Sendable {
    case greaterThan(field: String, date: Date)
    /// For fields stored as plain numbers (e.g. epoch seconds). Firestore never matches a number against a Timestamp.
    case greaterThanNumber(field: String, value: Double)
    case isIn(field: String, values: [String])
    case arrayContains(field: String, value: String)
}

public struct StoreQuery: Sendable {
    public var conditions: [StoreCondition]
    /// `true` combines the conditions with OR, `false` with AND.
    public var matchAny: Bool
    /// Caps the result size. Honoured on Apple platforms only (the Android build ignores it).
    public var limit: Int?
    /// Pages through a collection in document-id order: only documents after this id. Apple platforms only.
    public var startAfterDocumentId: String?

    public init(conditions: [StoreCondition] = [], matchAny: Bool = false, limit: Int? = nil,
                startAfterDocumentId: String? = nil) {
        self.conditions = conditions
        self.matchAny = matchAny
        self.limit = limit
        self.startAfterDocumentId = startAfterDocumentId
    }

    public static let all = StoreQuery()
}

/// Thin seam over Firestore so services can be tested without a Firebase backend.
public protocol FirestoreStoring: Sendable {
    func getDocuments(collection path: String, query: StoreQuery) async throws -> [StoreDocument]
    /// Returns `nil` when the document does not exist.
    func getDocument(path: String) async throws -> StoreDocument?
    /// Not async on purpose: Firestore queues the write offline and only acknowledges it once online.
    func setData(_ data: [String: Any], path: String, merge: Bool) throws
    func updateData(_ fields: [String: Any], path: String) async throws
    /// Live updates for one document; yields nil while it doesn't exist.
    func listen(path: String) -> AsyncStream<StoreDocument?>
    /// How many documents in this collection are still queued in the offline write cache, right now.
    /// Point-in-time, not persisted — only meaningful while asked for (e.g. the Sync status screen).
    func pendingWriteCount(collection path: String) async throws -> Int
}

public extension FirestoreStoring {
    /// One-shot fallback for stores without real-time support (tests).
    func listen(path: String) -> AsyncStream<StoreDocument?> {
        AsyncStream { continuation in
            let task = Task {
                continuation.yield(try? await getDocument(path: path))
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Default for stores without real pending-write tracking (tests, fakes).
    func pendingWriteCount(collection path: String) async throws -> Int { 0 }
}

#if os(Android)
private struct UncheckedSendable<T>: @unchecked Sendable {
    let value: T
}
#endif

private struct SendableListener: @unchecked Sendable {
    let value: ListenerRegistration
}

/// Values with special meaning to the store. Services use these so they don't import Firestore.
/// Adds elements to an array field on the server without rewriting it, so concurrent writers don't lose each other's
/// entries. Use as a field value in `setData`/`updateData`.
public struct StoreArrayUnion: @unchecked Sendable {
    public let elements: [Any]

    public init(_ elements: [Any]) {
        self.elements = elements
    }
}

public enum StoreSentinel {
    /// Replaced by the server's commit time. Use for sync cursors — client clocks drift.
    public static let serverTimestamp = "__apoorva_server_timestamp__"
    /// Removes the field. Only valid in `updateData` (and merging `setData`); a no-op marker string on Android.
    public static let deleteField = "__apoorva_delete_field__"
}

public final class FirebaseFirestoreStore: FirestoreStoring, @unchecked Sendable {
    private struct NotConfigured: Error {}

    /// Resolved on access, not at init. Throws instead of crashing when Firebase isn't configured (UI tests).
    private func database() throws -> Firestore {
        guard FirebaseApp.app() != nil else { throw NotConfigured() }
        return Firestore.firestore()
    }

    public init() {}

    public func getDocuments(collection path: String, query: StoreQuery) async throws -> [StoreDocument] {
        let collection = try database().collection(path)
        var firestoreQuery: Query = collection

        let filters = Self.filters(for: query)
        if !filters.isEmpty {
            firestoreQuery = collection.whereFilter(query.matchAny ? Filter.orFilter(filters) : Filter.andFilter(filters))
        }

        #if !os(Android)
        if let after = query.startAfterDocumentId {
            firestoreQuery = firestoreQuery.order(by: FieldPath.documentID()).start(after: [after])
        }
        if let limit = query.limit { firestoreQuery = firestoreQuery.limit(to: limit) }
        #endif

        let snapshot = try await firestoreQuery.getDocuments()
        return snapshot.documents.map { StoreDocument(id: $0.documentID, data: $0.data()) }
    }

    public func getDocument(path: String) async throws -> StoreDocument? {
        let snapshot = try await database().document(path).getDocument()
        guard snapshot.exists else { return nil }
        return StoreDocument(id: snapshot.documentID, data: snapshot.data() ?? [:])
    }

    public func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        #if os(Android)
        // skip-firebase's setData is async; fire it from a task to keep the protocol's offline-queued contract.
        let write = UncheckedSendable(value: (try database().document(path), Self.resolvingSentinels(data)))
        Task {
            do { try await write.value.0.setData(write.value.1, merge: merge) } catch { logger.error("setData failed: \(error)") }
        }
        #else
        try database().document(path).setData(Self.resolvingSentinels(data), merge: merge)
        #endif
    }

    public func updateData(_ fields: [String: Any], path: String) async throws {
        try await database().document(path).updateData(Self.resolvingSentinels(fields))
    }

    public func listen(path: String) -> AsyncStream<StoreDocument?> {
        AsyncStream { continuation in
            guard let db = try? database() else {
                continuation.yield(nil)
                continuation.finish()
                return
            }
            let registration = db.document(path).addSnapshotListener { snapshot, _ in
                guard let snapshot else { return }
                continuation.yield(snapshot.exists ? StoreDocument(id: snapshot.documentID, data: snapshot.data() ?? [:]) : nil)
            }
            let listener = SendableListener(value: registration)
            continuation.onTermination = { _ in listener.value.remove() }
        }
    }

    /// Cache-only, not a live listener: a listener that never gets a first server snapshot (e.g.
    /// offline with nothing cached yet for this path) would otherwise hang indefinitely and, since
    /// callers walk every collection sequentially, stall everything queued behind it.
    public func pendingWriteCount(collection path: String) async throws -> Int {
        let snapshot = try await database().collection(path).getDocuments(source: .cache)
        return snapshot.documents.filter { $0.metadata.hasPendingWrites }.count
    }

    static func filters(for query: StoreQuery) -> [Filter] {
        query.conditions.map { condition -> Filter in
            switch condition {
            case let .greaterThan(field, date):
                return Filter.whereField(field, isGreaterThan: Timestamp(date: date))
            case let .greaterThanNumber(field, value):
                return Filter.whereField(field, isGreaterThan: value)
            case let .isIn(field, values):
                return Filter.whereField(field, in: values)
            case let .arrayContains(field, value):
                return Filter.whereField(field, arrayContains: value)
            }
        }
    }

    static func resolvingSentinels(_ data: [String: Any]) -> [String: Any] {
        data.mapValues { value in
            if let string = value as? String, string == StoreSentinel.serverTimestamp {
                return FieldValue.serverTimestamp()
            }
            #if !os(Android)
            if let string = value as? String, string == StoreSentinel.deleteField {
                return FieldValue.delete()
            }
            #endif
            if let union = value as? StoreArrayUnion {
                return FieldValue.arrayUnion(union.elements)
            }
            return value
        }
    }
}

extension FirestoreStoring {
    /// Decodes every document in the collection, skipping (and logging) the ones that fail.
    func fetch<T: Decodable>(_ type: T.Type, collection path: String, query: StoreQuery = .all) async throws -> [T] {
        let documents = try await getDocuments(collection: path, query: query)
        var records: [T] = []
        for document in documents {
            do {
                // Legacy docs don't store their own id as a field; fall back to the doc ID.
                var data = document.data
                if data["id"] == nil {
                    data["id"] = document.id
                }
                records.append(try Firestore.Decoder().decode(type, from: data))
            } catch {
                logger.error("Failed to decode\(type): \(document.id) - \(error)")
            }
        }
        return records
    }

    /// `omitting` leaves those fields out of the write; with `merge` the stored values are kept.
    func set<T: Encodable>(_ value: T, path: String, merge: Bool = false, omitting keys: Set<String> = []) throws {
        var data = try Firestore.Encoder().encode(value)
        for key in keys { data.removeValue(forKey: key) }
        try setData(data, path: path, merge: merge)
    }
}
