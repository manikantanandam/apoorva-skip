//
//  StockCountSession.swift
//  ApoorvaModels
//

import Foundation

public struct StockCountLine: Codable, Sendable, Hashable, Identifiable {
    public var id: String { itemId }
    public let itemId: String
    public let itemName: String
    public let expectedQty: Int
    public var countedQty: Int?
    public var note: String?
    public var adjustedAt: Date?

    public init(itemId: String, itemName: String, expectedQty: Int, countedQty: Int? = nil, note: String? = nil, adjustedAt: Date? = nil) {
        self.itemId = itemId
        self.itemName = itemName
        self.expectedQty = expectedQty
        self.countedQty = countedQty
        self.note = note
        self.adjustedAt = adjustedAt
    }

    public var delta: Int? { countedQty.map { $0 - expectedQty } }
    public var isAdjusted: Bool { adjustedAt != nil }
}

public enum StockCountScope: Codable, Sendable, Hashable {
    case all
    case category(id: String, name: String)
    case search(query: String)

    public var title: String {
        switch self {
        case .all: "All items"
        case .category(_, let name): name
        case .search(let query): "\"\(query)\""
        }
    }
}

/// A periodic physical count, checked against `InventoryItem.currentStock` (design: stock count).
/// Finishing one only locks it and produces the report; stock is untouched. Mismatches are applied afterwards,
/// all at once or item by item, through the same `adjust(...)` path a manual adjustment uses (append-only ledger).
public struct StockCountSession: OrgDocument {
    public static let collection = "stockCountSessions"

    public let id: String
    public let number: Int
    public let scope: StockCountScope
    public var lines: [StockCountLine]
    public let startedAt: Date
    public let startedBy: String
    public var completedAt: Date?
    public var completedBy: String?
    public var locked: Bool
    public var updatedAt: Date?
    public var isDeleted: Bool

    public init(id: String = UUID().uuidString, number: Int, scope: StockCountScope, lines: [StockCountLine],
                startedAt: Date = Date(), startedBy: String, completedAt: Date? = nil, completedBy: String? = nil,
                locked: Bool = false, updatedAt: Date? = nil, isDeleted: Bool = false) {
        self.id = id
        self.number = number
        self.scope = scope
        self.lines = lines
        self.startedAt = startedAt
        self.startedBy = startedBy
        self.completedAt = completedAt
        self.completedBy = completedBy
        self.locked = locked
        self.updatedAt = updatedAt
        self.isDeleted = isDeleted
    }

    public var variance: [StockCountLine] { lines.filter { $0.countedQty != nil && $0.delta != 0 } }
    public var pendingAdjustments: [StockCountLine] { variance.filter { !$0.isAdjusted } }

    public var csvReport: String {
        var text = "Item,Expected,Counted,Difference,Adjusted\n"
        for line in variance {
            text += "\(line.itemName),\(line.expectedQty),\(line.countedQty ?? 0),\(line.delta ?? 0),\(line.isAdjusted ? "yes" : "no")\n"
        }
        return text
    }
}
