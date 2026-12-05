//
//  InstrumentedFirestoreStoreTests.swift
//  ApoorvaServices
//

import Testing
import Foundation
@testable import ApoorvaServices

private final class RecordingAnalytics: AnalyticsServicing, @unchecked Sendable {
    private(set) var events: [AnalyticsEvent] = []

    func log(_ event: AnalyticsEvent) { events.append(event) }
    func setUserProperty(_ value: String?, forName name: String) {}
    func setUserId(_ id: String?) {}
    func setAnalyticsCollectionEnabled(_ enabled: Bool) {}

    func events(named name: String) -> [AnalyticsEvent] { events.filter { $0.name == name } }
}

private struct StoreFailure: Error {}

private final class FailingStore: FirestoreStoring, @unchecked Sendable {
    func getDocuments(collection path: String, query: StoreQuery) async throws -> [StoreDocument] { throw StoreFailure() }
    func getDocument(path: String) async throws -> StoreDocument? { throw StoreFailure() }
    func setData(_ data: [String: Any], path: String, merge: Bool) throws {}
    func updateData(_ fields: [String: Any], path: String) async throws { throw StoreFailure() }
}

struct InstrumentedFirestoreStoreTests {
    private func makeSUT() -> (InstrumentedFirestoreStore, MockFirestoreStore, RecordingAnalytics) {
        let base = MockFirestoreStore()
        base.documents["organizations/o1/customers/a"] = ["name": "A"]
        base.documents["organizations/o1/customers/b"] = ["name": "B"]
        let analytics = RecordingAnalytics()
        return (InstrumentedFirestoreStore(wrapping: base, analytics: analytics), base, analytics)
    }

    @Test func collectionNameDropsEveryDocumentId() {
        #expect(InstrumentedFirestoreStore.collectionName(for: "organizations/o1/customers/0123") == "organizations/customers")
        #expect(InstrumentedFirestoreStore.collectionName(for: "organizations/o1/customers") == "organizations/customers")
        #expect(InstrumentedFirestoreStore.collectionName(for: "users/u1") == "users")
    }

    @Test func flushLogsOneUsageEventWithTheDocumentsRead() async throws {
        let (store, _, analytics) = makeSUT()
        _ = try await store.getDocuments(collection: "organizations/o1/customers", query: .all)
        _ = try await store.getDocuments(collection: "organizations/o1/customers", query: .all)
        store.flushUsage()

        let usage = analytics.events(named: "firestore_usage")
        #expect(usage.count == 1)
        #expect(usage.first?.parameters["operation"] == .string("get_documents"))
        #expect(usage.first?.parameters["collection"] == .string("organizations/customers"))
        #expect(usage.first?.parameters["calls"] == .int(2))
        #expect(usage.first?.parameters["docs_read"] == .int(4))
    }

    @Test func emptyQueryStillCountsOneRead() async throws {
        let (store, _, analytics) = makeSUT()
        _ = try await store.getDocuments(collection: "organizations/o1/sales", query: .all)
        store.flushUsage()
        #expect(analytics.events(named: "firestore_usage").first?.parameters["docs_read"] == .int(1))
    }

    @Test func writesAreCountedButReadNothing() async throws {
        let (store, _, analytics) = makeSUT()
        try store.setData(["name": "C"], path: "organizations/o1/customers/c", merge: true)
        store.flushUsage()
        let usage = analytics.events(named: "firestore_usage").first
        #expect(usage?.parameters["operation"] == .string("set_data"))
        #expect(usage?.parameters["docs_read"] == .int(0))
    }

    @Test func failuresLogAnErrorEventAndCountInTheBucket() async {
        let analytics = RecordingAnalytics()
        let store = InstrumentedFirestoreStore(wrapping: FailingStore(), analytics: analytics)
        await #expect(throws: StoreFailure.self) { _ = try await store.getDocument(path: "users/u1") }
        store.flushUsage()

        #expect(analytics.events(named: "firestore_error").first?.parameters["reason"] == .string("StoreFailure"))
        #expect(analytics.events(named: "firestore_error").first?.parameters["collection"] == .string("users"))
        #expect(analytics.events(named: "firestore_usage").first?.parameters["errors"] == .int(1))
    }

    @Test func flushesAutomaticallyAfterEnoughCalls() async throws {
        let base = MockFirestoreStore()
        let analytics = RecordingAnalytics()
        let store = InstrumentedFirestoreStore(wrapping: base, analytics: analytics, flushEveryCalls: 3)
        for _ in 0..<3 { _ = try await store.getDocument(path: "users/u1") }
        #expect(analytics.events(named: "firestore_usage").count == 1)
    }

    @Test func flushWithNothingBufferedLogsNothing() {
        let (store, _, analytics) = makeSUT()
        store.flushUsage()
        #expect(analytics.events.isEmpty)
    }
}
