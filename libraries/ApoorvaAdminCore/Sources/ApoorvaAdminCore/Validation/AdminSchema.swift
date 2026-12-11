//
//  AdminSchema.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaModels

/// What a field should look like for both the Swift app (docs/12, `ApoorvaModels`) and the Flutter app
/// (`manikantanandam/apoorva_app`). A doc is wrong when either app would fail to decode it or would silently
/// substitute a default.
public struct AdminFieldRule: Sendable {
    public let name: String
    /// Raw types the field may hold. `null` is accepted only when listed.
    public let types: Set<AdminFieldType>
    public let required: Bool
    /// A whole number: a `double` with a fractional part is wrong (Swift decodes it to 0).
    public let integer: Bool
    public let allowed: Set<String>?
    public let caseInsensitive: Bool
    /// Rules for each map element of an array, or for the entries of a map.
    public let elements: [AdminFieldRule]
    /// For a map of numbers keyed by an enum (e.g. sale `payments`): the keys allowed.
    public let mapKeys: Set<String>?
    /// Numbers that look like milliseconds are wrong (the apps write seconds).
    public let seconds: Bool

    static let number: Set<AdminFieldType> = [.int, .double]

    init(_ name: String, _ types: Set<AdminFieldType>, required: Bool = false, integer: Bool = false,
         allowed: Set<String>? = nil, caseInsensitive: Bool = false, elements: [AdminFieldRule] = [],
         mapKeys: Set<String>? = nil, seconds: Bool = false) {
        self.name = name
        self.types = types
        self.required = required
        self.integer = integer
        self.allowed = allowed
        self.caseInsensitive = caseInsensitive
        self.elements = elements
        self.mapKeys = mapKeys
        self.seconds = seconds
    }

    var expected: String {
        let names = types.map(\.rawValue).sorted().joined(separator: " or ")
        guard let allowed else { return names }
        return "\(names) (\(allowed.sorted().joined(separator: ", ")))"
    }
}

public struct AdminCollectionSchema: Sendable {
    public let rules: [AdminFieldRule]
    /// Checks the document id and returns a message when it's wrong.
    let idCheck: (@Sendable (String, [String: AdminFieldValue]) -> String?)?
    let documentCheck: (@Sendable ([String: AdminFieldValue]) -> [String])?

    init(_ rules: [AdminFieldRule],
         idCheck: (@Sendable (String, [String: AdminFieldValue]) -> String?)? = nil,
         documentCheck: (@Sendable ([String: AdminFieldValue]) -> [String])? = nil) {
        self.rules = rules
        self.idCheck = idCheck
        self.documentCheck = documentCheck
    }
}

public enum AdminSchemas {
    /// The schema for a collection name (the last path component of its parent), or nil when it isn't checked.
    public static func schema(for collection: String) -> AdminCollectionSchema? {
        all[collection]
    }

    private typealias Rule = AdminFieldRule

    private static func values<E: RawRepresentable & CaseIterable>(_ type: E.Type) -> Set<String> where E.RawValue == String {
        Set(E.allCases.map(\.rawValue))
    }

    private static let money = Rule.number

    /// Fields every org document may carry (docs/12 §5). `updatedAt` is a Timestamp, except on daily summaries.
    private static let common = [
        Rule("isDeleted", [.bool]),
        Rule("updatedAt", [.timestamp])
    ]

    private static let all: [String: AdminCollectionSchema] = [
        "users": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("email", [.string], required: true),
            Rule("role", [.string], allowed: values(AppUserRole.self).union(["support"])),
            Rule("createdAt", [.timestamp], required: true),
            Rule("updatedTimestamp", money, seconds: true),
            Rule("assignedOrgs", [.array], elements: [
                Rule("orgId", [.string], required: true), Rule("name", [.string], required: true)
            ]),
            Rule("assignedOrgIds", [.array]),
            Rule("orgMembership", [.map])
        ], documentCheck: { fields in
            guard case .array(let orgs)? = fields["assignedOrgs"], !orgs.isEmpty else { return [] }
            let snapshotIds = Set(orgs.compactMap { value -> String? in
                if case .map(let map) = value, case .string(let id)? = map["orgId"] { return id }
                return nil
            })
            var assigned: Set<String> = []
            if case .array(let ids)? = fields["assignedOrgIds"] {
                assigned = Set(ids.compactMap { if case .string(let id) = $0 { id } else { nil } })
            }
            return assigned == snapshotIds ? [] : ["assignedOrgIds doesn't match assignedOrgs, so membership queries miss this user."]
        }),
        "organizations": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("createdAt", [.timestamp], required: true),
            Rule("status", [.string], allowed: ["active", "inactive", "pending", "trial", "suspended", "blocked", "deleted"],
                 caseInsensitive: true),
            Rule("accounts", [.array], elements: [
                Rule("name", [.string], required: true),
                Rule("type", [.string], required: true, allowed: ["cash", "bank", "upi"]),
                Rule("currentBalance", money, required: true)
            ])
        ]),
        "inventory": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("currentStock", money, required: true, integer: true),
            Rule("billMachineNumber", money, required: true, integer: true),
            Rule("isHotkey", [.bool], required: true),
            Rule("lastSoldDate", [.timestamp, .null])
        ]),
        "customers": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("phone", [.string], required: true),
            Rule("createdAt", [.timestamp], required: true),
            Rule("lastPurchaseDate", [.timestamp, .null]),
            Rule("birthday", [.timestamp, .null]),
            Rule("totalSales", money, integer: true),
            Rule("totalAmountSpent", money)
        ], idCheck: { id, fields in
            if case .string(let phone)? = fields["phone"], phone != id { return "Document ID should equal phone (\(phone))." }
            return nil
        }),
        "sales": AdminCollectionSchema(common + [
            Rule("timestamp", [.timestamp], required: true),
            Rule("staffId", [.string], required: true),
            Rule("customerName", [.string], required: true),
            Rule("customerPhone", [.string], required: true),
            Rule("source", [.string], required: true),
            Rule("status", [.string], required: true),
            Rule("subtotal", money, required: true),
            Rule("overallDiscountPercent", money, required: true),
            Rule("overallDiscountAmount", money, required: true),
            Rule("roundOff", money, required: true),
            Rule("netPayable", money, required: true),
            Rule("payments", [.map], required: true, mapKeys: values(PaymentMode.self)),
            Rule("items", [.array], required: true, elements: [
                Rule("cat_id", [.string], required: true),
                Rule("qty", money, integer: true),
                Rule("stickerPrice", money),
                Rule("finalPrice", money),
                Rule("discountType", [.string], allowed: ["percentage", "amount", "finalPrice"])
            ])
        ]),
        "cashflow": AdminCollectionSchema([
            Rule("id", [.string], required: true),
            Rule("timestamp", [.timestamp], required: true),
            Rule("updatedAt", [.timestamp], required: true),
            Rule("particulars", [.string], required: true),
            Rule("amount", money, required: true),
            Rule("category", [.string], required: true),
            Rule("transactionType", [.string], required: true, allowed: ["credit", "debit"]),
            Rule("paymentMode", [.string], required: true, allowed: ["cash", "upi"]),
            Rule("timestampInMs", money, seconds: true),
            Rule("updatedAtInMs", money, seconds: true),
            Rule("isDeleted", [.bool], required: true)
        ]),
        "dailyCashflowSummaries": AdminCollectionSchema([
            Rule("id", [.string], required: true),
            Rule("date", [.timestamp], required: true),
            Rule("updatedAt", money, required: true, seconds: true),
            Rule("locked", [.bool], required: true),
            Rule("openingBalances", [.array], required: true, elements: balance),
            Rule("closingBalances", [.array], elements: balance)
        ], idCheck: { id, _ in
            id.range(of: #"^\d{2}-\d{2}-\d{4}$"#, options: .regularExpression) == nil
                ? "Document ID should be dd-MM-yyyy." : nil
        }),
        "heldBills": AdminCollectionSchema(common + [
            Rule("customerName", [.string], required: true),
            Rule("customerPhone", [.string], required: true),
            Rule("total", money, required: true),
            Rule("items", [.array], required: true),
            Rule("createdAt", [.timestamp], required: true)
        ]),
        "stores": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("vertical", [.string], required: true, allowed: values(Vertical.self)),
            Rule("address", [.string], required: true),
            Rule("phone", [.string], required: true),
            Rule("billPrefix", [.string], required: true),
            Rule("isLive", [.bool], required: true),
            Rule("createdAt", [.timestamp], required: true)
        ]),
        "categories": AdminCollectionSchema(common + [
            Rule("name", [.string], required: true),
            Rule("sortOrder", money, required: true, integer: true)
        ]),
        "stockMovements": AdminCollectionSchema(common + [
            Rule("itemId", [.string], required: true),
            Rule("itemName", [.string], required: true),
            Rule("delta", money, required: true),
            Rule("reason", [.string], required: true, allowed: values(StockMovementReason.self)),
            Rule("createdAt", [.timestamp], required: true),
            Rule("createdBy", [.string], required: true)
        ]),
        "customerLedger": AdminCollectionSchema(common + [
            Rule("customerPhone", [.string], required: true),
            Rule("customerName", [.string], required: true),
            Rule("kind", [.string], required: true, allowed: values(LedgerEntryKind.self)),
            Rule("amount", money, required: true),
            Rule("createdAt", [.timestamp], required: true),
            Rule("createdBy", [.string], required: true)
        ]),
        "supplierLedger": AdminCollectionSchema(common + [
            Rule("kind", [.string], required: true, allowed: values(SupplierLedgerKind.self))
        ]),
        "orders": AdminCollectionSchema(common + [
            Rule("status", [.string], required: true, allowed: values(OrderStatus.self)),
            Rule("fulfilment", [.string], required: true, allowed: values(OrderFulfilment.self))
        ]),
        "warrantyClaims": AdminCollectionSchema(common + [
            Rule("action", [.string], required: true, allowed: values(WarrantyAction.self))
        ]),
        "expenses": AdminCollectionSchema(common + [
            Rule("category", [.string], required: true, allowed: values(ExpenseCategory.self))
        ]),
        "attendance": AdminCollectionSchema(common + [
            Rule("status", [.string], required: true, allowed: values(AttendanceStatus.self))
        ]),
        "salaryPayments": AdminCollectionSchema(common + [
            Rule("kind", [.string], required: true, allowed: ["salary", "advance"])
        ])
    ]

    private static let balance = [
        Rule("id", [.string], required: true),
        Rule("name", [.string], required: true),
        Rule("balance", money, required: true)
    ]
}
