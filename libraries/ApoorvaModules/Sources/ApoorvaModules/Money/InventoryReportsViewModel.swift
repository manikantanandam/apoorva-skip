//
//  InventoryReportsViewModel.swift
//  ApoorvaModules
//
//  Inventory reports: item-wise sales and profit for a period, plus items that did not sell in it.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository

public enum InventoryReportPeriod: String, CaseIterable, Sendable {
    case today = "Today", week = "Week", month = "Month", lastMonth = "Last month"
    case last3Months = "3 months", thisYear = "This year", allTime = "All time"

    /// Nil for all time, which has no bounds.
    func range(now: Date = Date()) -> DateInterval? {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now))!
        switch self {
        case .today: return InsightsPeriod.today.ranges(now: now).current
        case .week: return InsightsPeriod.week.ranges(now: now).current
        case .month: return InsightsPeriod.month.ranges(now: now).current
        case .lastMonth: return InsightsPeriod.lastMonth.ranges(now: now).current
        case .last3Months:
            let thisMonth = calendar.dateInterval(of: .month, for: now)!.start
            return DateInterval(start: calendar.date(byAdding: .month, value: -2, to: thisMonth)!, end: tomorrow)
        case .thisYear:
            return DateInterval(start: calendar.dateInterval(of: .year, for: now)!.start, end: tomorrow)
        case .allTime: return nil
        }
    }
}

public enum InventoryItemSort: String, CaseIterable, Sendable {
    case revenue = "Revenue", quantity = "Quantity", profit = "Profit"
}

public struct ItemReportRow: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let quantity: Double
    public let revenue: Double
    /// Revenue less cost; nil when the item has no cost price or is sold by weight.
    public let profit: Double?
    /// Nil for items no longer in inventory (custom lines, deleted items).
    public let stockLeft: Int?
    public let unit: String?
}

@MainActor
@Observable
public final class InventoryReportsViewModel {
    public var sort: InventoryItemSort = .revenue { didSet { if sort != oldValue { recompute() } } }
    public var period: InventoryReportPeriod = .month { didSet { if period != oldValue { recompute() } } }

    public private(set) var isLoaded = false
    public private(set) var itemRows: [ItemReportRow] = []
    public private(set) var deadStock: [InventoryItem] = []

    private var sales: [Sale] = []
    private var items: [InventoryItem] = []

    private let saleRepository: SaleRepositoryProtocol
    private let inventoryRepository: InventoryItemRepositoryProtocol

    public init(saleRepository: SaleRepositoryProtocol, inventoryRepository: InventoryItemRepositoryProtocol) {
        self.saleRepository = saleRepository
        self.inventoryRepository = inventoryRepository
    }

    public func load() async {
        sales = ((try? await saleRepository.getSales()) ?? []).filter { !$0.isCancelled && !$0.isDeleted }
        items = ((try? await inventoryRepository.getInventoryItems()) ?? []).filter { !$0.isDeleted }
        isLoaded = true
        recompute()
    }

    private func recompute() {
        let range = period.range()
        let periodSales = range.map { range in sales.filter { range.contains($0.timestamp) } } ?? sales
        itemRows = Self.itemRows(sales: periodSales, items: items, sort: sort)
        let soldIds = Set(itemRows.map(\.id))
        deadStock = items.filter { $0.currentStock > 0 && !soldIds.contains($0.id) }
            .sorted { Double($0.currentStock) * ($0.costPrice ?? 0) > Double($1.currentStock) * ($1.costPrice ?? 0) }
    }

    static func itemRows(sales: [Sale], items: [InventoryItem], sort: InventoryItemSort) -> [ItemReportRow] {
        let byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var totals: [String: (name: String, quantity: Double, revenue: Double, profit: Double?)] = [:]
        for sale in sales {
            let sign: Double = sale.isReturn ? -1 : 1
            for line in sale.items where !line.categoryId.hasPrefix("custom-") && !line.categoryId.hasPrefix("package:") {
                let quantity = (line.weight ?? Double(line.qty)) * sign
                let amount = line.totalAmount * sign
                var lineProfit: Double?
                if let unitCost = byId[line.categoryId]?.costPrice, line.weight == nil {
                    lineProfit = amount - unitCost * Double(line.qty) * sign
                }
                let current = totals[line.categoryId] ?? (line.categoryName, 0, 0, nil)
                let profit = lineProfit.map { (current.profit ?? 0) + $0 } ?? current.profit
                totals[line.categoryId] = (current.name, current.quantity + quantity, current.revenue + amount, profit)
            }
        }
        let rows = totals.map { id, total in
            ItemReportRow(id: id, name: byId[id]?.name ?? total.name, quantity: total.quantity, revenue: total.revenue,
                          profit: total.profit, stockLeft: byId[id]?.currentStock, unit: byId[id]?.unit)
        }
        switch sort {
        case .revenue: return rows.sorted { $0.revenue > $1.revenue }
        case .quantity: return rows.sorted { $0.quantity > $1.quantity }
        case .profit: return rows.sorted { ($0.profit ?? -.infinity) > ($1.profit ?? -.infinity) }
        }
    }

    public var deadStockValue: Double { deadStock.reduce(0) { $0 + Double($1.currentStock) * ($1.costPrice ?? 0) } }

    public var totalRevenue: Double { itemRows.reduce(0) { $0 + $1.revenue } }
    public var totalQuantity: Double { itemRows.reduce(0) { $0 + $1.quantity } }
    public var isEmpty: Bool { items.isEmpty && itemRows.isEmpty }
}
