import Testing
import Foundation
@testable import ApoorvaAdminCore

struct AdminDataServiceTests {
    private let admin = AdminActor(id: "admin-1", name: "Admin")
    private let salePath = "organizations/org1/sales/s1"

    private func makeServices(readOnly: Bool = false) -> (AdminServices, InMemoryStore, AdminWriteGate) {
        let store = InMemoryStore()
        let gate = AdminWriteGate(isReadOnly: readOnly)
        store.seed(salePath, ["total": 100, "note": "hi", "isDeleted": false, "updatedAt": Date(timeIntervalSince1970: 1)])
        store.seed("organizations/org1/sales/s2", ["total": 5])
        store.seed("organizations/org1/dailyCashflowSummaries/d1", ["updatedAt": 1_700_000_000.5, "locked": true])
        store.seed("organizations/org1/inventory/i1", ["name": "Pen", "blob": Data([1])])
        store.seed("users/u1", ["email": "a@x.com"])
        return (AdminServices(store: store, gate: gate), store, gate)
    }

    private func latestAudit(_ store: InMemoryStore) -> [String: Any]? {
        store.paths(in: "adminAuditEvents").compactMap { store.data(at: $0) }
            .max { ($0["createdAt"] as? Date ?? .distantPast) < ($1["createdAt"] as? Date ?? .distantPast) }
    }

    // MARK: Browsing

    @Test func listsDocumentsWithLimitAndTypes() async throws {
        let (services, _, _) = makeServices()
        let page = try await services.data.listDocuments(collection: "organizations/org1/sales", limit: 1)
        #expect(page.count == 1)
        let all = try await services.data.listDocuments(collection: "organizations/org1/sales", limit: 10)
        #expect(all.map(\.documentId) == ["s1", "s2"])
        #expect(all[0].fields["total"] == .int(100))
        #expect(all[0].fields["isDeleted"] == .bool(false))
    }

    // MARK: Editing

    @Test func planShowsDiffWithoutWriting() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [
            AdminFieldEdit(field: "total", value: .int(120)),
            AdminFieldEdit(field: "note", value: .string("hi"))   // unchanged: dropped
        ])
        #expect(plan.changes == [AdminFieldChange(field: "total", before: .int(100), after: .int(120))])
        #expect(store.data(at: salePath)?["total"] as? Int == 100)
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
    }

    @Test func applyWritesAuditWithTypedSnapshotsThenUpdates() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "total", value: .int(120))])
        try await services.data.apply(plan, reason: "typo", actor: admin)

        let doc = try #require(store.data(at: salePath))
        #expect(doc["total"] as? Int == 120)
        #expect(doc["serverUpdatedAt"] as? String == "__apoorva_server_timestamp__")
        #expect(doc["updatedAt"] is Date)

        let audit = try #require(latestAudit(store))
        #expect(audit["action"] as? String == "data.edit")
        #expect(audit["before"] as? [String: String] == ["total": "100"])
        #expect(audit["after"] as? [String: String] == ["total": "120"])
        #expect(audit["undo"] != nil)
    }

    @Test func updatedAtKeepsLegacyNumberType() async throws {
        let (services, store, _) = makeServices()
        let path = "organizations/org1/dailyCashflowSummaries/d1"
        let plan = try await services.data.plan(documentPath: path, edits: [AdminFieldEdit(field: "locked", value: .bool(false))])
        try await services.data.apply(plan, reason: "reopen", actor: admin)
        #expect(store.data(at: path)?["updatedAt"] is Double)
        #expect(store.data(at: path)?["locked"] as? Bool == false)
    }

    @Test func topLevelDocumentsOnlyTouchUpdatedAtWhenPresent() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: "users/u1", edits: [AdminFieldEdit(field: "email", value: .string("b@x.com"))])
        #expect(plan.bookkeeping.isEmpty)
        #expect(!plan.touchesServerTimestamp)
        try await services.data.apply(plan, reason: "fix", actor: admin)
        #expect(store.data(at: "users/u1")?["updatedAt"] == nil)
    }

    @Test func rejectsBadFieldNamesNoOpsAndUnsupportedFields() async {
        let (services, _, _) = makeServices()
        for name in ["", "a.b", "a/b", " x", "id"] {
            await #expect(throws: AdminError.self) {
                try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: name, value: .int(1))])
            }
        }
        await #expect(throws: AdminError.nothingToChange) {
            try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "total", value: .int(100))])
        }
        await #expect(throws: AdminError.self) {
            try await services.data.plan(documentPath: "organizations/org1/inventory/i1",
                                         edits: [AdminFieldEdit(field: "blob", value: .string("x"))])
        }
    }

    @Test func applyRequiresReasonAndWritableGate() async throws {
        let (services, store, gate) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "total", value: .int(1))])
        await #expect(throws: AdminError.reasonRequired) {
            try await services.data.apply(plan, reason: " ", actor: admin)
        }
        gate.setReadOnly(true)
        await #expect(throws: AdminError.readOnly) {
            try await services.data.apply(plan, reason: "x", actor: admin)
        }
        #expect(store.paths(in: "adminAuditEvents").isEmpty)
        #expect(store.data(at: salePath)?["total"] as? Int == 100)
    }

    @Test func staleEditIsRefused() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "total", value: .int(1))])
        store.seed(salePath, ["total": 999])   // someone else edited meanwhile
        await #expect(throws: AdminError.conflict("“total”")) {
            try await services.data.apply(plan, reason: "x", actor: admin)
        }
        #expect(store.data(at: salePath)?["total"] as? Int == 999)
    }

    @Test func addAndRemoveFields() async throws {
        let (services, store, _) = makeServices()
        var plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "tag", value: .string("vip"))])
        try await services.data.apply(plan, reason: "add", actor: admin)
        #expect(store.data(at: salePath)?["tag"] as? String == "vip")

        plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "tag", value: nil)])
        try await services.data.apply(plan, reason: "remove", actor: admin, action: "data.removeField")
        #expect(store.data(at: salePath)?["tag"] == nil)
    }

    @Test func softDeleteAndRestoreViaIsDeleted() async throws {
        let (services, store, _) = makeServices()
        var plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "isDeleted", value: .bool(true))])
        try await services.data.apply(plan, reason: "dup", actor: admin, action: "data.softDelete")
        #expect(store.data(at: salePath)?["isDeleted"] as? Bool == true)
        plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "isDeleted", value: .bool(false))])
        try await services.data.apply(plan, reason: "oops", actor: admin, action: "data.restore")
        #expect(store.data(at: salePath)?["isDeleted"] as? Bool == false)
    }

    // MARK: Undo

    @Test func undoRestoresValuesAndRemovesAddedFields() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [
            AdminFieldEdit(field: "total", value: .int(120)),
            AdminFieldEdit(field: "tag", value: .string("new"))
        ])
        try await services.data.apply(plan, reason: "edit", actor: admin)
        let event = try #require(try await services.audit.recentEvents().first)
        #expect(event.isUndoable)

        try await services.data.undo(eventId: event.id, reason: "mistake", actor: admin)
        let doc = try #require(store.data(at: salePath))
        #expect(doc["total"] as? Int == 100)
        #expect(doc["tag"] == nil)

        // The edit has been reversed, so undoing it again must be refused.
        await #expect(throws: AdminError.self) {
            try await services.data.undo(eventId: event.id, reason: "again", actor: admin)
        }
    }

    @Test func undoRefusedWhenFieldChangedSince() async throws {
        let (services, store, _) = makeServices()
        let plan = try await services.data.plan(documentPath: salePath, edits: [AdminFieldEdit(field: "total", value: .int(120))])
        try await services.data.apply(plan, reason: "edit", actor: admin)
        store.seed(salePath, ["total": 555])
        let event = try #require(try await services.audit.recentEvents().first)
        await #expect(throws: AdminError.conflict("“total”")) {
            try await services.data.undo(eventId: event.id, reason: "x", actor: admin)
        }
    }

    @Test func nonDataEventsAreNotUndoable() async throws {
        let (services, store, _) = makeServices()
        store.seed("organizations/org9", ["name": "N", "status": "Active"])
        try await services.orgs.setStatus(orgId: "org9", to: .suspended, reason: "x", actor: admin)
        let event = try #require(try await services.audit.recentEvents().first)
        #expect(!event.isUndoable)
        await #expect(throws: AdminError.self) {
            try await services.data.undo(eventId: event.id, reason: "x", actor: admin)
        }
    }

    // MARK: View models

    @MainActor @Test func browserAndEditorFlow() async throws {
        let (services, store, _) = makeServices()
        let browser = DataBrowserViewModel(data: services.data, orgService: services.orgs)
        await browser.select(orgId: "org1")
        await browser.select(collection: "sales")
        #expect(browser.collectionPath == "organizations/org1/sales")
        #expect(browser.documents.count == 2)
        browser.searchText = "hi"
        #expect(browser.filtered.map(\.documentId) == ["s1"])

        let editor = DocumentEditorViewModel(service: services.data, actor: admin, document: browser.documents[0])
        await editor.stageEdit(field: "total", type: .int, text: "abc")
        #expect(editor.stagedPlan == nil)
        #expect(editor.errorMessage != nil)

        await editor.stageEdit(field: "total", type: .int, text: "130")
        #expect(editor.stagedPlan?.changes.count == 1)
        #expect(await editor.commit(reason: "fix"))
        #expect(editor.document.fields["total"] == .int(130))
        #expect(store.data(at: salePath)?["total"] as? Int == 130)

        await editor.stageSoftDelete(true)
        #expect(await editor.commit(reason: "dup"))
        #expect(editor.document.isSoftDeleted)
    }
}
