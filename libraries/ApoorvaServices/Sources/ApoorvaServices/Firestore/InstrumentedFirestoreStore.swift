//
//  InstrumentedFirestoreStore.swift
//  ApoorvaServices
//

import Foundation
import ManiLogger

private let logger = AppLogger(category: .network)

/// Something that can push its buffered counters out, e.g. at the end of a sync pass.
public protocol UsageFlushing: Sendable {
    func flushUsage()
}

/// Wraps any `FirestoreStoring` and records, per operation and collection, how many calls ran, how many
/// documents were read, how many failed and how long they took. Counters are logged as one `firestore_usage`
/// event per bucket (not one per call) so Firestore cost can be watched in GA4/BigQuery without flooding it.
/// Failures also log `firestore_error` straight away. Only collection names are sent, never document ids.
public final class InstrumentedFirestoreStore: FirestoreStoring, UsageFlushing, @unchecked Sendable {
    private struct Bucket {
        var calls = 0
        var docsRead = 0
        var errors = 0
        var totalMs = 0
        var maxMs = 0
    }

    private let base: FirestoreStoring
    private let analytics: AnalyticsServicing
    private let crashReporting: CrashReportingServicing?
    private let flushEveryCalls: Int
    private let flushEverySeconds: TimeInterval
    private let lock = NSLock()
    private var buckets: [String: Bucket] = [:]
    private var callsSinceFlush = 0
    private var lastFlush = Date()

    public init(wrapping base: FirestoreStoring, analytics: AnalyticsServicing, crashReporting: CrashReportingServicing? = nil,
                flushEveryCalls: Int = 100, flushEverySeconds: TimeInterval = 300) {
        self.base = base
        self.analytics = analytics
        self.crashReporting = crashReporting
        self.flushEveryCalls = flushEveryCalls
        self.flushEverySeconds = flushEverySeconds
    }

    // MARK: - FirestoreStoring

    public func getDocuments(collection path: String, query: StoreQuery) async throws -> [StoreDocument] {
        let start = Date()
        do {
            let documents = try await base.getDocuments(collection: path, query: query)
            // An empty result still costs one read.
            record("get_documents", path: path, start: start, docsRead: max(1, documents.count))
            return documents
        } catch {
            recordFailure("get_documents", path: path, start: start, error: error)
            throw error
        }
    }

    public func aggregate(collection path: String, query: StoreQuery, sumFields: [String]) async throws -> StoreAggregate {
        let start = Date()
        do {
            let result = try await base.aggregate(collection: path, query: query, sumFields: sumFields)
            // Aggregations bill about one read per 1,000 matching index entries, minimum one.
            record("aggregate", path: path, start: start, docsRead: max(1, (result.count + 999) / 1000))
            return result
        } catch {
            recordFailure("aggregate", path: path, start: start, error: error)
            throw error
        }
    }

    public func getDocument(path: String) async throws -> StoreDocument? {
        let start = Date()
        do {
            let document = try await base.getDocument(path: path)
            record("get_document", path: path, start: start, docsRead: 1)
            return document
        } catch {
            recordFailure("get_document", path: path, start: start, error: error)
            throw error
        }
    }

    public func setData(_ data: [String: Any], path: String, merge: Bool) throws {
        let start = Date()
        do {
            try base.setData(data, path: path, merge: merge)
            record("set_data", path: path, start: start, docsRead: 0)
        } catch {
            recordFailure("set_data", path: path, start: start, error: error)
            throw error
        }
    }

    public func updateData(_ fields: [String: Any], path: String) async throws {
        let start = Date()
        do {
            try await base.updateData(fields, path: path)
            record("update_data", path: path, start: start, docsRead: 0)
        } catch {
            recordFailure("update_data", path: path, start: start, error: error)
            throw error
        }
    }

    /// Every snapshot the listener delivers is a billed read, so each one is counted as it passes through.
    public func listen(path: String) -> AsyncStream<StoreDocument?> {
        let upstream = base.listen(path: path)
        return AsyncStream { continuation in
            let task = Task {
                for await document in upstream {
                    self.record("listen", path: path, start: Date(), docsRead: 1)
                    continuation.yield(document)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Cache-only, so it costs no Firestore reads and isn't counted.
    public func pendingWriteCount(collection path: String) async throws -> Int {
        try await base.pendingWriteCount(collection: path)
    }

    // MARK: - Counters

    public func flushUsage() {
        lock.lock()
        let snapshot = buckets
        buckets = [:]
        callsSinceFlush = 0
        lastFlush = Date()
        lock.unlock()
        for (key, bucket) in snapshot where bucket.calls > 0 {
            let parts = key.split(separator: "|", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { continue }
            analytics.log(.firestoreUsage(operation: parts[0], collection: parts[1], calls: bucket.calls, docsRead: bucket.docsRead,
                                          errors: bucket.errors, avgMs: bucket.totalMs / bucket.calls, maxMs: bucket.maxMs))
        }
    }

    private func record(_ operation: String, path: String, start: Date, docsRead: Int) {
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let collection = Self.collectionName(for: path)
        logger.debug("firestore \(operation) \(collection) ok docs=\(docsRead) ms=\(ms)")
        add(operation, collection: collection, docsRead: docsRead, failed: false, ms: ms)
    }

    private func recordFailure(_ operation: String, path: String, start: Date, error: Error) {
        let ms = Int(Date().timeIntervalSince(start) * 1000)
        let collection = Self.collectionName(for: path)
        let reason = String(describing: type(of: error))
        logger.error("firestore \(operation) \(collection) failed ms=\(ms): \(error)")
        analytics.log(.firestoreError(operation: operation, collection: collection, reason: reason))
        crashReporting?.recordNonFatal(error, context: "firestore.\(operation).\(collection)")
        add(operation, collection: collection, docsRead: 0, failed: true, ms: ms)
    }

    private func add(_ operation: String, collection: String, docsRead: Int, failed: Bool, ms: Int) {
        lock.lock()
        var bucket = buckets["\(operation)|\(collection)", default: Bucket()]
        bucket.calls += 1
        bucket.docsRead += docsRead
        if failed { bucket.errors += 1 }
        bucket.totalMs += ms
        bucket.maxMs = max(bucket.maxMs, ms)
        buckets["\(operation)|\(collection)"] = bucket
        callsSinceFlush += 1
        let due = callsSinceFlush >= flushEveryCalls || Date().timeIntervalSince(lastFlush) >= flushEverySeconds
        lock.unlock()
        if due { flushUsage() }
    }

    /// "organizations/abc/customers/0123" -> "organizations/customers": keeps the collection names, drops every id.
    static func collectionName(for path: String) -> String {
        path.split(separator: "/").enumerated().filter { $0.offset % 2 == 0 }.map { String($0.element) }.joined(separator: "/")
    }
}
