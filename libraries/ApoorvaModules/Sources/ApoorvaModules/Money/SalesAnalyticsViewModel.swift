//
//  SalesAnalyticsViewModel.swift
//  ApoorvaModules
//
//  Sales-only analytics: revenue trend, payment mix, top items and categories, staff sales.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository

@MainActor
@Observable
public final class SalesAnalyticsViewModel {
    public var period: InsightsPeriod = .week {
        didSet { if period != oldValue { Task { await load() } } }
    }

    public private(set) var periodSales: [Sale] = []
    public private(set) var previousRevenue: Double = 0
    public private(set) var members: [Member] = []

    private let saleRepository: SaleRepositoryProtocol
    private let memberRepository: any OrgCollectionRepositoryProtocol<Member>

    public init(saleRepository: SaleRepositoryProtocol, memberRepository: any OrgCollectionRepositoryProtocol<Member>) {
        self.saleRepository = saleRepository
        self.memberRepository = memberRepository
    }

    public func load() async {
        let ranges = period.ranges()
        let current = (try? await saleRepository.getSales(from: ranges.current.start, to: ranges.current.end)) ?? []
        let previous = (try? await saleRepository.getSales(from: ranges.previous.start, to: ranges.previous.end)) ?? []
        periodSales = current.filter { !$0.isCancelled && ranges.current.contains($0.timestamp) }
        previousRevenue = previous.filter { !$0.isCancelled && ranges.previous.contains($0.timestamp) }.reduce(0) { $0 + $1.signedTotal }
        members = (try? await memberRepository.all()) ?? []
    }

    public var metrics: ShopMetrics { ShopMetrics(sales: periodSales, items: [], expenses: []) }

    public var trend: String? {
        guard previousRevenue > 0 else { return nil }
        let change = Int(((metrics.revenue - previousRevenue) / previousRevenue * 100).rounded())
        return "\(change >= 0 ? "+" : "")\(change)%"
    }

    /// Sales per day (per 3 hours for Today) across the period.
    public var salesSeries: [Double] {
        let calendar = Calendar.current
        let range = period.ranges().current
        if period == .today {
            return (0..<8).map { slot in
                let start = range.start.addingTimeInterval(Double(slot) * 3 * 3600)
                let end = start.addingTimeInterval(3 * 3600)
                return periodSales.filter { $0.timestamp >= start && $0.timestamp < end }.reduce(0) { $0 + $1.signedTotal }
            }
        }
        var values: [Double] = []
        var day = range.start
        while day < range.end && day <= Date() {
            values.append(periodSales.filter { calendar.isDate($0.timestamp, inSameDayAs: day) }.reduce(0) { $0 + $1.signedTotal })
            day = calendar.date(byAdding: .day, value: 1, to: day)!
        }
        return values
    }

    public var topItems: [ShopMetrics.ItemTotal] { Array(metrics.topItems.prefix(5)) }

    /// Revenue by the category recorded on each sold line.
    public var topCategories: [(name: String, amount: Double)] {
        var totals: [String: Double] = [:]
        for sale in periodSales where !sale.isReturn {
            for line in sale.items where !line.categoryId.hasPrefix("custom-") {
                totals[line.categoryName, default: 0] += line.totalAmount
            }
        }
        return Array(totals.map { (name: $0.key, amount: $0.value) }.sorted { $0.amount > $1.amount }.prefix(5))
    }

    public func memberName(_ id: String) -> String {
        members.first { $0.id == id }?.name ?? (id.isEmpty ? "Unknown" : "Staff")
    }

    public var staffSales: [(id: String, name: String, bills: Int, amount: Double)] {
        Dictionary(grouping: periodSales, by: \.staffId).map { id, bills in
            (id, memberName(id), bills.filter { !$0.isReturn }.count, bills.reduce(0) { $0 + $1.signedTotal })
        }
        .sorted { $0.amount > $1.amount }
    }
}
