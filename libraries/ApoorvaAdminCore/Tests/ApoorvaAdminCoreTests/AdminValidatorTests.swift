import Testing
import Foundation
import ApoorvaServices
@testable import ApoorvaAdminCore

struct AdminValidatorTests {
    private func document(_ path: String, _ data: [String: Any]) -> AdminDocument {
        AdminDocument(path: path, document: StoreDocument(id: String(path.split(separator: "/").last ?? ""), data: data))
    }

    private let now = Date()

    private func validSale() -> [String: Any] {
        ["timestamp": now, "staffId": "s", "customerName": "Walk-in", "customerPhone": "", "source": "POS",
         "status": "Completed", "subtotal": 10.0, "overallDiscountPercent": 0, "overallDiscountAmount": 0,
         "roundOff": 0, "netPayable": 10.0, "payments": ["cash": 10.0],
         "items": [["cat_id": "c1", "qty": 1, "stickerPrice": 10.0, "finalPrice": 10.0, "discountType": "finalPrice"]]]
    }

    @Test func validSaleHasNoIssues() {
        #expect(document("organizations/o/sales/s1", validSale()).issues.isValid)
    }

    @Test func unknownCollectionsAndExtraFieldsAreNeverFlagged() {
        #expect(document("adminAuditEvents/a", ["whatever": 1]).issues.isValid)
        var sale = validSale()
        sale["brandNewField"] = "x"
        #expect(document("organizations/o/sales/s1", sale).issues.isValid)
    }

    @Test func saleProblemsAreReportedOnTheirField() {
        var sale = validSale()
        sale["timestamp"] = nil
        sale["netPayable"] = "10"
        sale["payments"] = ["cheque": 5.0]
        sale["items"] = [["cat_id": "c1", "qty": 1.5, "discountType": "weird"]]
        let issues = document("organizations/o/sales/s1", sale).issues
        #expect(issues.missing.keys.contains("timestamp"))
        #expect(issues.fields["netPayable"]?.contains("found string") == true)
        #expect(issues.fields["payments"]?.contains("Unknown key “cheque”") == true)
        #expect(issues.fields["items"]?.contains("[0].qty") == true)
        #expect(issues.fields["items"]?.contains("[0].discountType") == true)
    }

    @Test func numberIsNotATimestampAndZeroIsNotABool() {
        let issues = document("organizations/o/customers/9", [
            "name": "A", "phone": "9", "createdAt": 1_700_000_000, "isDeleted": 0
        ]).issues
        #expect(issues.fields["createdAt"] != nil)
        #expect(issues.fields["isDeleted"] != nil)
    }

    @Test func customerIdMustMatchPhone() {
        let issues = document("organizations/o/customers/111", ["name": "A", "phone": "222", "createdAt": now]).issues
        #expect(issues.document.count == 1)
    }

    @Test func userLegacyStringDateAndRoleAreFlagged() {
        let issues = document("users/u", [
            "name": "A", "email": "a@x.com", "role": "owner", "createdAt": "31 March 2026 at 19:53:12 UTC+05:30"
        ]).issues
        #expect(issues.fields["createdAt"]?.contains("found string") == true)
        #expect(issues.fields["role"] != nil)
        #expect(document("users/u", ["name": "A", "email": "a@x.com", "role": "support", "createdAt": now]).issues.isValid)
    }

    @Test func userOrgIdsMustMatchSnapshots() {
        let orgs: [[String: Any]] = [["orgId": "o1", "name": "One"]]
        let bad = document("users/u", ["name": "A", "email": "e", "createdAt": now, "assignedOrgs": orgs]).issues
        #expect(bad.document.count == 1)
        let good = document("users/u", ["name": "A", "email": "e", "createdAt": now, "assignedOrgs": orgs,
                                         "assignedOrgIds": ["o1"]]).issues
        #expect(good.isValid)
    }

    @Test func inventoryFractionalStockAndStringDateAreFlagged() {
        let issues = document("organizations/o/inventory/i", [
            "name": "Pen", "currentStock": 5.5, "billMachineNumber": 3.0, "isHotkey": false, "lastSoldDate": "yesterday"
        ]).issues
        #expect(issues.fields["currentStock"] != nil)
        #expect(issues.fields["billMachineNumber"] == nil)
        #expect(issues.fields["lastSoldDate"] != nil)
    }

    @Test func summariesUseNumericUpdatedAtAndDateId() {
        let good = document("organizations/o/dailyCashflowSummaries/31-03-2026", [
            "id": "31-03-2026", "date": now, "updatedAt": 1_700_000_000, "locked": false,
            "openingBalances": [["id": "a", "name": "Cash", "balance": 5.0]]
        ]).issues
        #expect(good.isValid)
        let bad = document("organizations/o/dailyCashflowSummaries/2026-03-31", [
            "id": "x", "date": now, "updatedAt": now, "locked": false, "openingBalances": [["id": "a"]]
        ]).issues
        #expect(bad.document.count == 1)
        #expect(bad.fields["updatedAt"] != nil)
        #expect(bad.fields["openingBalances"]?.contains("[0].balance is missing") == true)
    }

    @Test func millisecondValuesAreFlaggedOnSecondFields() {
        let issues = document("organizations/o/cashflow/c", [
            "id": "c", "timestamp": now, "updatedAt": now, "particulars": "p", "amount": 1.0, "category": "x",
            "transactionType": "debit", "paymentMode": "card", "isDeleted": false, "timestampInMs": 1_700_000_000_000
        ]).issues
        #expect(issues.fields["timestampInMs"]?.contains("milliseconds") == true)
        #expect(issues.fields["paymentMode"] != nil)
    }

    @Test func organizationStatusIsCaseInsensitive() {
        let ok = document("organizations/o", ["name": "A", "createdAt": now, "status": "Active"]).issues
        #expect(ok.isValid)
        let bad = document("organizations/o", ["name": "A", "createdAt": now, "status": "Gone"]).issues
        #expect(bad.fields["status"] != nil)
    }

    @MainActor @Test func browserCountsAndFiltersInvalidDocuments() async throws {
        let store = InMemoryStore()
        store.seed("organizations/o/customers/1", ["name": "A", "phone": "1", "createdAt": now])
        store.seed("organizations/o/customers/2", ["name": "B", "phone": "9", "createdAt": now])
        let gate = AdminWriteGate(isReadOnly: false)
        let services = AdminServices(store: store, gate: gate)
        let model = DataBrowserViewModel(data: services.data, orgService: services.orgs)
        await model.select(orgId: "o")
        await model.select(collection: "customers")
        #expect(model.documents.count == 2)
        #expect(model.invalidCount == 1)
        #expect(model.issues.keys.sorted() == ["organizations/o/customers/2"])
        model.showOnlyInvalid = true
        #expect(model.filtered.map(\.documentId) == ["2"])
    }
}
