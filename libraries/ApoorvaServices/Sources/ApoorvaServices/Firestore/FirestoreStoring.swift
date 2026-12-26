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
    /// `from <= field < to` on a Timestamp field; either bound may be omitted.
    case dateRange(field: String, from: Date?, to: Date?)
    case equalsString(field: String, value: String)
}

/// A server-side count and sums over a query, without downloading the documents.
public struct StoreAggregate: Sendable, Equatable {
    public let count: Int
    /// Sum of each requested numeric field (documents where it is missing or not a number add nothing).
    public let sums: [String: Double]

    public init(count: Int, sums: [String: Double] = [:]) {
        self.count = count
        self.sums = sums
    }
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
    /// Counts the documents matching `query` and sums `sumFields`. Real stores do this on the server (billed as
    /// about one read per 1,000 index entries); the default reads the documents and adds them up.
    func aggregate(collection path: String, query: StoreQuery, sumFields: [String]) async throws -> StoreAggregate
}

public extension FirestoreStoring {
    func aggregate(collection path: String, query: StoreQuery, sumFields: [String]) async throws -> StoreAggregate {
        try await aggregateByReading(collection: path, query: query, sumFields: sumFields)
    }

    /// Client-side aggregate: downloads every matching document. Fallback only.
    func aggregateByReading(collection path: String, query: StoreQuery, sumFields: [String]) async throws -> StoreAggregate {
        let documents = try await getDocuments(collection: path, query: query)
        var sums: [String: Double] = [:]
        for field in sumFields {
            sums[field] = documents.reduce(0) { total, document in
                switch document.data[field] {
                case let value as Double: total + value
                case let value as Int: total + Double(value)
                default: total
                }
            }
        }
        return StoreAggregate(count: documents.count, sums: sums)
    }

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

/// Removes elements from an array field on the server. Counterpart of `StoreArrayUnion`.
public struct StoreArrayRemove: @unchecked Sendable {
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
        // Firestore adds an implicit orderBy for every inequality field in an OR query, so a document that lacks any
        // one of those fields is dropped even when it matches another branch. Legacy (v1) docs lack the v2 sync
        // fields (`updatedAt`, `serverUpdatedAt`), so a combined OR returned nothing for them. Run each branch on
        // its own and union by document id instead.
        if query.matchAny, query.conditions.count > 1 {
            var merged: [String: StoreDocument] = [:]
            for condition in query.conditions {
                var branch = query
                branch.conditions = [condition]
                branch.matchAny = false
                for document in try await getDocuments(collection: path, query: branch) { merged[document.id] = document }
            }
            logger.info("firestore getDocuments path=\(path) union of \(query.conditions.count) branches -> \(merged.count) unique docs")
            return merged.values.sorted { $0.id < $1.id }
        }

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
        // Info level on purpose: production drops debug logs, and this is the only place that sees the raw server answer.
        // `fromCache == true` means the SDK answered from its local cache without reaching the server.
        #if !os(Android)
        logger.info("firestore getDocuments path=\(path) matchAny=\(query.matchAny) conditions=\(query.conditions.count) raw=\(snapshot.documents.count) fromCache=\(snapshot.metadata.isFromCache)")
        #else
        logger.info("firestore getDocuments path=\(path) matchAny=\(query.matchAny) conditions=\(query.conditions.count) raw=\(snapshot.documents.count)")
        #endif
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
        query.conditions.flatMap { condition -> [Filter] in
            switch condition {
            case let .greaterThan(field, date):
                return [Filter.whereField(field, isGreaterThan: Timestamp(date: date))]
            case let .greaterThanNumber(field, value):
                return [Filter.whereField(field, isGreaterThan: value)]
            case let .isIn(field, values):
                return [Filter.whereField(field, in: values)]
            case let .arrayContains(field, value):
                return [Filter.whereField(field, arrayContains: value)]
            case let .dateRange(field, from, to):
                var bounds: [Filter] = []
                // `Filter` has no >=, so "from <= field" is "field > the instant just before from".
                if let from { bounds.append(Filter.whereField(field, isGreaterThan: Self.instant(justBefore: from))) }
                if let to { bounds.append(Filter.whereField(field, isLessThan: Timestamp(date: to))) }
                return bounds
            case let .equalsString(field, value):
                return [Filter.whereField(field, isEqualTo: value)]
            }
        }
    }

    /// The Timestamp one nanosecond before `date`.
    static func instant(justBefore date: Date) -> Timestamp {
        let timestamp = Timestamp(date: date)
        if timestamp.nanoseconds > 0 {
            return Timestamp(seconds: timestamp.seconds, nanoseconds: timestamp.nanoseconds - 1)
        }
        return Timestamp(seconds: timestamp.seconds - 1, nanoseconds: 999_999_999)
    }

    public func aggregate(collection path: String, query: StoreQuery, sumFields: [String]) async throws -> StoreAggregate {
        #if os(Android)
        return try await aggregateByReading(collection: path, query: query, sumFields: sumFields)
        #else
        let collection = try database().collection(path)
        var firestoreQuery: Query = collection
        let filters = Self.filters(for: query)
        if !filters.isEmpty {
            firestoreQuery = collection.whereFilter(query.matchAny ? Filter.orFilter(filters) : Filter.andFilter(filters))
        }
        let fields = [AggregateField.count()] + sumFields.map { AggregateField.sum($0) }
        let snapshot = try await firestoreQuery.aggregate(fields).getAggregation(source: .server)
        var sums: [String: Double] = [:]
        for field in sumFields {
            sums[field] = (snapshot.get(AggregateField.sum(field)) as? NSNumber)?.doubleValue ?? 0
        }
        return StoreAggregate(count: (snapshot.get(AggregateField.count()) as? NSNumber)?.intValue ?? 0, sums: sums)
        #endif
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
            if let removal = value as? StoreArrayRemove {
                return FieldValue.arrayRemove(removal.elements)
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
