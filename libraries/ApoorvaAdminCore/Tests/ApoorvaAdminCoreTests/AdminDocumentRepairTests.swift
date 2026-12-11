import Testing
import Foundation
import ApoorvaServices
@testable import ApoorvaAdminCore

struct AdminDocumentRepairTests {
    private func user(_ extra: [String: Any]) -> AdminDocument {
        var data: [String: Any] = ["name": "N", "email": "n@x.com", "createdAt": Date()]
        data.merge(extra) { _, new in new }
        return AdminDocument(path: "users/u1", document: StoreDocument(id: "u1", data: data))
    }

    private let snapshot: [String: Any] = ["orgId": "o1", "name": "Org", "accentColor": "#FF5733"]

    @Test func missingAssignedOrgIdsIsFilledFromAssignedOrgs() throws {
        let fixes = AdminDocumentRepair.suggestions(for: user(["assignedOrgs": [snapshot]]))
        let fix = try #require(fixes.first { $0.id == "assignedOrgIds" })
        #expect(fix.edits == [AdminFieldEdit(field: "assignedOrgIds", value: .array([.string("o1")]))])
    }

    @Test func existingOrgIdsAreKeptWhenAddingMissingOnes() throws {
        let fixes = AdminDocumentRepair.suggestions(for: user(["assignedOrgs": [snapshot], "assignedOrgIds": ["o0"]]))
        let fix = try #require(fixes.first { $0.id == "assignedOrgIds" })
        #expect(fix.edits.first?.value == .array([.string("o0"), .string("o1")]))
    }

    @Test func consistentMembershipHasNoSuggestion() {
        #expect(AdminDocumentRepair.suggestions(for: user(["assignedOrgs": [snapshot], "assignedOrgIds": ["o1"]])).isEmpty)
    }

    @Test func stringCreatedAtBecomesTimestamp() throws {
        let fixes = AdminDocumentRepair.suggestions(for: user(["createdAt": "2026-03-31T14:23:12Z"]))
        let fix = try #require(fixes.first { $0.id == "createdAt" })
        guard case .timestamp? = fix.edits.first?.value else {
            Issue.record("Expected a timestamp")
            return
        }
    }

    @Test func unparseableStringGetsNoSuggestion() {
        #expect(AdminDocumentRepair.suggestions(for: user(["createdAt": "yesterday"])).isEmpty)
    }

    @Test func millisecondsBecomeSeconds() throws {
        let fixes = AdminDocumentRepair.suggestions(for: user(["updatedTimestamp": 1_792_860_127_837.0]))
        let fix = try #require(fixes.first { $0.id == "updatedTimestamp" })
        #expect(fix.edits.first?.value == .double(1_792_860_127.837))
    }
}
