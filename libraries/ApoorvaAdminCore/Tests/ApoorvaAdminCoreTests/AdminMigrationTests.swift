import Testing
import Foundation
@testable import ApoorvaAdminCore

struct AdminMigrationTests {
    private let admin = AdminActor(id: "admin-1", name: "Admin")

    private func makeService(readOnly: Bool = false) -> (AdminMigrationService, InMemoryStore, AdminWriteGate, AdminAuditService) {
        let store = InMemoryStore()
        let gate = AdminWriteGate(isReadOnly: readOnly)
        let audit = AdminAuditService(store: store)
        let directory = FileManager.default.temporaryDirectory.appending(path: "mig-\(UUID().uuidString)")
        let service = AdminMigrationService(store: store, audit: audit, gate: gate,
                                            backups: AdminBackupStore(directory: directory), pause: .zero)
        return (service, store, gate, audit)
    }

    private func seedCustomers(_ store: InMemoryStore) {
        // An all-orgs scan lists the organization documents first.
        store.seed("organizations/o1", ["name": "One"])
        store.seed("organizations/o2", ["name": "Two"])
        store.seed("organizations/o1/customers/c1", ["name": "A"])
        store.seed("organizations/o1/customers/c2", ["name": "B", "isDeleted": true])
        store.seed("organizations/o2/customers/c3", ["name": "C"])
    }

    private let backfill = BackfillFieldMigration(field: "isDeleted", value: .bool(false))

    // MARK: Pure migrations

    @Test func backfillOnlyAddsWhenAbsent() {
        let missing = AdminDocument(path: "a/1", document: .init(id: "1", data: ["x": 1]))
        let present = AdminDocument(path: "a/2", document: .init(id: "2", data: ["isDeleted": true]))
        #expect(backfill.edits(for: missing) == [AdminFieldEdit(field: "isDeleted", value: .bool(false))])
        #expect(backfill.edits(for: present).isEmpty)
    }

    @Test func legacyDateParsesConsoleAndIsoText() throws {
        let migration = LegacyDateMigration(field: "createdAt")
        let text = AdminDocument(path: "u/1", document: .init(id: "1", data: ["createdAt": "31 March 2026 at 19:53:12 UTC+05:30"]))
        let edit = try #require(migration.edits(for: text).first)
        // 19:53:12 at +05:30 is 14:23:12 UTC.
        #expect(edit.value == .timestamp(Date(timeIntervalSince1970: 1_774_966_992)))

        let iso = AdminDocument(path: "u/2", document: .init(id: "2", data: ["createdAt": "2026-03-31T14:23:12Z"]))
        #expect(migration.edits(for: iso).first?.value == edit.value)
    }

    @Test func legacyDateLeavesNumbersTimestampsAndJunkAlone() {
        let migration = LegacyDateMigration(field: "createdAt")
        let values: [Any] = [1_700_000_000, Date(), "not a date"]
        for value in values {
            let document = AdminDocument(path: "u/1", document: .init(id: "1", data: ["createdAt": value]))
            #expect(migration.edits(for: document).isEmpty)
        }
    }

    // MARK: Scan

    @Test func scanAcrossOrgsIsReadOnly() async throws {
        let (service, store, _, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        #expect(report.scanned == 3)
        #expect(report.affected == 2)
        #expect(Set(report.items.map(\.path)) == ["organizations/o1/customers/c1", "organizations/o2/customers/c3"])
        #expect(!report.isCapped)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] == nil)
    }

    @Test func scanPagesThroughLargeCollections() async throws {
        let (service, store, _, _) = makeService()
        for index in 0..<(AdminMigrationService.pageSize * 2 + 10) {
            store.seed("organizations/o1/customers/c\(String(format: "%05d", index))", ["name": "n"])
        }
        let report = try await service.scan(backfill, scope: .org(id: "o1", collection: "customers"), maxDocuments: 10_000)
        #expect(report.scanned == AdminMigrationService.pageSize * 2 + 10)
        #expect(report.affected == report.scanned)
    }

    @Test func scanStopsAtTheDocumentCap() async throws {
        let (service, store, _, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"), maxDocuments: 2)
        #expect(report.scanned == 2)
        #expect(report.isCapped)
    }

    // MARK: Apply

    @Test func applyBacksUpAuditsWritesAndIsIdempotent() async throws {
        let (service, store, _, audit) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        let run = try await service.apply(report, reason: "backfill", actor: admin)

        #expect(run.applied == 2 && run.skipped == 0 && run.failed == 0)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] as? Bool == false)
        #expect(store.data(at: "organizations/o1/customers/c1")?["serverUpdatedAt"] != nil)
        #expect(store.data(at: "organizations/o1/customers/c2")?["isDeleted"] as? Bool == true)   // untouched

        let backups = service.backups.list()
        #expect(backups.count == 1 && backups[0].documentCount == 2 && !backups[0].isRolledBack)

        let actions = try await audit.recentEvents().map(\.action)
        #expect(actions.contains("migration.apply") && actions.contains("migration.finish"))

        // Nothing left to do on a second pass.
        let again = try await service.scan(backfill, scope: .allOrgs("customers"))
        #expect(again.affected == 0)
        await #expect(throws: AdminError.nothingToChange) {
            try await service.apply(again, reason: "x", actor: admin)
        }
    }

    @Test func applyRequiresReasonAndWritableGate() async throws {
        let (service, store, gate, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        await #expect(throws: AdminError.reasonRequired) {
            try await service.apply(report, reason: " ", actor: admin)
        }
        gate.setReadOnly(true)
        await #expect(throws: AdminError.readOnly) {
            try await service.apply(report, reason: "x", actor: admin)
        }
        #expect(service.backups.list().isEmpty)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] == nil)
    }

    @Test func documentsChangedSinceTheScanAreSkipped() async throws {
        let (service, store, _, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        store.seed("organizations/o1/customers/c1", ["name": "A", "isDeleted": true])   // fixed by someone else
        store.seed("organizations/o2/customers/c3", [:])                                  // (still absent: fine)
        let run = try await service.apply(report, reason: "x", actor: admin)
        #expect(run.skipped == 1)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] as? Bool == true)
    }

    // MARK: Rollback

    @Test func rollbackRestoresAndRemovesAddedFields() async throws {
        let (service, store, _, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        let run = try await service.apply(report, reason: "backfill", actor: admin)

        let rolledBack = try await service.rollback(runId: run.id, reason: "wrong", actor: admin)
        #expect(rolledBack.applied == 2)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] == nil)
        #expect(store.data(at: "organizations/o1/customers/c1")?["name"] as? String == "A")
        #expect(service.backups.list().first?.isRolledBack == true)
    }

    @Test func rollbackSkipsDocumentsEditedAfterTheRun() async throws {
        let (service, store, _, _) = makeService()
        seedCustomers(store)
        let report = try await service.scan(backfill, scope: .allOrgs("customers"))
        let run = try await service.apply(report, reason: "backfill", actor: admin)
        store.seed("organizations/o1/customers/c1", ["name": "A", "isDeleted": true])   // edited since

        let rolledBack = try await service.rollback(runId: run.id, reason: "wrong", actor: admin)
        #expect(rolledBack.applied == 1 && rolledBack.skipped == 1)
        #expect(store.data(at: "organizations/o1/customers/c1")?["isDeleted"] as? Bool == true)
    }

    @Test func rollbackOfLegacyDatesRestoresTheText() async throws {
        let (service, store, _, _) = makeService()
        store.seed("users/u1", ["createdAt": "31 March 2026 at 19:53:12 UTC+05:30"])
        let report = try await service.scan(LegacyDateMigration(field: "createdAt"), scope: .topLevel("users"))
        let run = try await service.apply(report, reason: "dates", actor: admin)
        #expect(store.data(at: "users/u1")?["createdAt"] is Date)

        _ = try await service.rollback(runId: run.id, reason: "undo", actor: admin)
        #expect(store.data(at: "users/u1")?["createdAt"] as? String == "31 March 2026 at 19:53:12 UTC+05:30")
    }

    @Test func rollbackOfUnknownRunThrows() async {
        let (service, _, _, _) = makeService()
        await #expect(throws: AdminError.self) {
            try await service.rollback(runId: "nope", reason: "x", actor: admin)
        }
    }

    // MARK: View model

    @MainActor @Test func viewModelScanApplyAndValidation() async throws {
        let services = AdminServices(store: InMemoryStore(), gate: AdminWriteGate())
        let model = MigrationsViewModel(service: services.migrations, orgService: services.orgs, actor: admin)

        model.field = ""
        model.scan()
        #expect(model.phase == .idle)
        #expect(model.errorMessage != nil)

        model.kind = .backfillField
        model.field = "isDeleted"
        model.valueType = .bool
        model.valueText = "maybe"
        model.scan()
        #expect(model.phase == .idle)   // invalid value text
    }
}
