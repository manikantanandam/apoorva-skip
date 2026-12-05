//
//  InsightsFeatureMetrics.swift
//  ApoorvaModules
//
//  Per-feature insight metrics: stock, cashflow, suppliers and people.
//

import Foundation
import ApoorvaModels

extension InsightsViewModel {
    // MARK: Stock

    public var stockValueAtCost: Double {
        items.reduce(0) { $0 + Double(max(0, $1.currentStock)) * ($1.costPrice ?? 0) }
    }

    public var stockValueAtSell: Double {
        items.reduce(0) { $0 + Double(max(0, $1.currentStock)) * ($1.sellPrice ?? 0) }
    }

    public var outOfStockItems: [InventoryItem] { items.filter { $0.currentStock <= 0 } }

    public var lowStockItems: [InventoryItem] {
        items.filter { $0.currentStock > 0 && $0.isLowStock }.sorted { $0.currentStock < $1.currentStock }
    }

    /// Stock value at cost per category, largest first.
    public var stockByCategory: [(name: String, amount: Double)] {
        var totals: [String: Double] = [:]
        for item in items {
            totals[item.categoryId ?? "", default: 0] += Double(max(0, item.currentStock)) * (item.costPrice ?? 0)
        }
        let named = totals.filter { $0.value > 0 }.map { id, amount in
            (name: categories.first { $0.id == id }?.name ?? "Uncategorised", amount: amount)
        }
        return Array(named.sorted { $0.amount > $1.amount }.prefix(5))
    }

    // MARK: Cashflow

    private var periodTransactions: [CashflowTransaction] { transactions.filter { ranges.current.contains($0.timestamp) } }
    public var cashIn: Double { periodTransactions.filter { $0.transactionType == .credit }.reduce(0) { $0 + $1.amount } }
    public var cashOut: Double { periodTransactions.filter { $0.transactionType == .debit }.reduce(0) { $0 + $1.amount } }

    /// Net cash movement per day (per 3 hours for Today).
    public var cashNetSeries: [Double] {
        let calendar = Calendar.current
        let range = ranges.current
        let signed: (CashflowTransaction) -> Double = { $0.transactionType == .credit ? $0.amount : -$0.amount }
        if period == .today {
            return (0..<8).map { slot in
                let start = range.start.addingTimeInterval(Double(slot) * 3 * 3600)
                let end = start.addingTimeInterval(3 * 3600)
                return periodTransactions.filter { $0.timestamp >= start && $0.timestamp < end }.reduce(0) { $0 + signed($1) }
            }
        }
        var values: [Double] = []
        var day = range.start
        while day < range.end && day <= Date() {
            values.append(periodTransactions.filter { calendar.isDate($0.timestamp, inSameDayAs: day) }.reduce(0) { $0 + signed($1) })
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return values
    }

    public var expensesByCategory: [(name: String, amount: Double)] {
        Dictionary(grouping: periodExpenses, by: \.category)
            .map { (name: $0.key.title, amount: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.amount > $1.amount }
    }

    public var periodDayCloses: [DayClose] {
        dayCloses.filter { ranges.current.contains($0.date) }.sorted { $0.date > $1.date }
    }

    /// Sum of counted minus expected cash over the period's day closes.
    public var cashDifference: Double { periodDayCloses.reduce(0) { $0 + $1.difference } }

    // MARK: Suppliers

    private var periodPurchases: [Purchase] { purchases.filter { ranges.current.contains($0.createdAt) } }
    public var purchaseTotal: Double { periodPurchases.reduce(0) { $0 + ($1.isReturn ? -$1.total : $1.total) } }
    public var purchaseBillCount: Int { periodPurchases.filter { !$0.isReturn }.count }
    public var totalOwedToSuppliers: Double { suppliers.reduce(0) { $0 + max(0, supplierLedger.owed(to: $1)) } }

    public var topSuppliers: [(name: String, bills: Int, amount: Double)] {
        let bills: [Purchase] = periodPurchases.filter { !$0.isReturn }
        let grouped: [String: [Purchase]] = Dictionary(grouping: bills, by: \.supplierId)
        var rows: [(name: String, bills: Int, amount: Double)] = []
        for group in grouped.values {
            let amount: Double = group.reduce(0) { $0 + $1.total }
            rows.append((name: group.first?.supplierName ?? "Supplier", bills: group.count, amount: amount))
        }
        return Array(rows.sorted { $0.amount > $1.amount }.prefix(5))
    }

    public var supplierDues: [(name: String, amount: Double)] {
        suppliers.map { (name: $0.name, amount: supplierLedger.owed(to: $0)) }
            .filter { $0.amount > 0 }.sorted { $0.amount > $1.amount }.prefix(5).map { $0 }
    }

    // MARK: People

    private var periodAttendance: [AttendanceRecord] { attendance.filter { ranges.current.contains($0.day) } }

    public func attendanceCount(_ status: AttendanceStatus) -> Int { periodAttendance.filter { $0.status == status }.count }

    /// Present days per member (a half day counts as 0.5).
    public var attendanceByMember: [(name: String, days: Double)] {
        let grouped: [String: [AttendanceRecord]] = Dictionary(grouping: periodAttendance, by: \.memberId)
        var rows: [(name: String, days: Double)] = []
        for records in grouped.values {
            var days: Double = 0
            for record in records {
                if record.status == .present { days += 1 } else if record.status == .half { days += 0.5 }
            }
            rows.append((name: records.first?.memberName ?? "Staff", days: days))
        }
        return rows.sorted { $0.days > $1.days }
    }

    private var periodSalaryPayments: [SalaryPayment] { salaryPayments.filter { ranges.current.contains($0.createdAt) } }
    public var salaryPaid: Double { periodSalaryPayments.filter { $0.kind == .salary }.reduce(0) { $0 + $1.amount } }
    public var advancesGiven: Double { periodSalaryPayments.filter { $0.kind == .advance }.reduce(0) { $0 + $1.amount } }
}
