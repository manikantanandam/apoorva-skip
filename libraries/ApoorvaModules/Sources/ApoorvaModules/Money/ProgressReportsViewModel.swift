//
//  ProgressReportsViewModel.swift
//  ApoorvaModules
//
//  Monthly and yearly progress: sales and cashflow totals per month or year, each compared with the one before.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository

public enum ProgressGranularity: String, CaseIterable, Sendable {
    case monthly = "Monthly", yearly = "Yearly"

    var component: Calendar.Component { self == .monthly ? .month : .year }
    /// Periods added each time the user asks for earlier ones.
    var pageSize: Int { self == .monthly ? 12 : 5 }
}

public struct ProgressRow: Identifiable, Sendable {
    public let id: Date
    public let label: String
    public let sales: Double
    public let bills: Int
    public let cashIn: Double
    public let cashOut: Double
    /// Percent change in sales against the period before, nil when that period had none.
    public let salesChange: Double?

    public var net: Double { cashIn - cashOut }
    public var averageBill: Double { bills > 0 ? sales / Double(bills) : 0 }
}

@MainActor
@Observable
public final class ProgressReportsViewModel {
    public var granularity: ProgressGranularity {
        didSet { if granularity != oldValue { recompute() } }
    }

    /// 0 is the latest page; each higher page is the pageSize periods before the previous one.
    public let page: Int

    public private(set) var isLoaded = false
    public let showsCashflow: Bool

    private var sales: [Sale] = []
    private var transactions: [CashflowTransaction] = []
    public private(set) var rows: [ProgressRow] = []

    private let saleRepository: SaleRepositoryProtocol
    private let cashflowRepository: CashflowTransactionRepositoryProtocol

    public init(saleRepository: SaleRepositoryProtocol, cashflowRepository: CashflowTransactionRepositoryProtocol,
                showsCashflow: Bool = true, page: Int = 0, granularity: ProgressGranularity = .monthly) {
        self.page = page
        self.granularity = granularity
        self.saleRepository = saleRepository
        self.cashflowRepository = cashflowRepository
        self.showsCashflow = showsCashflow
    }

    public func load() async {
        sales = ((try? await saleRepository.getSales()) ?? []).filter { !$0.isCancelled }
        transactions = showsCashflow
            ? ((try? await cashflowRepository.getCashflowTransactions()) ?? []).filter {
                !$0.isDeleted && $0.category != .internalTransfer && $0.transactionType != .unknown
            }
            : []
        isLoaded = true
        recompute()
    }

    private func recompute() {
        rows = Self.rows(sales: sales, transactions: transactions, granularity: granularity,
                         offset: granularity.pageSize * page, count: granularity.pageSize)
    }

    /// "Jan 2025 – Dec 2025", used as the title of earlier pages.
    public var rangeTitle: String {
        guard let newest = rows.first, let oldest = rows.last else { return "Progress reports" }
        return "\(oldest.label) – \(newest.label)"
    }

    /// True while some sale or cashflow entry is older than the oldest row shown.
    public var hasEarlier: Bool {
        guard let oldest = rows.last?.id else { return false }
        return sales.contains { $0.timestamp < oldest } || transactions.contains { $0.timestamp < oldest }
    }

    /// Month or year of the oldest sale or cashflow entry, e.g. "Dec 2025".
    public var earliestLabel: String? {
        let dates = sales.map(\.timestamp) + transactions.map(\.timestamp)
        guard let oldest = dates.min() else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = granularity == .monthly ? "MMM yyyy" : "yyyy"
        return formatter.string(from: oldest)
    }

    /// Newest first. One extra older period is bucketed only so the oldest shown row has a change figure.
    static func rows(sales: [Sale], transactions: [CashflowTransaction], granularity: ProgressGranularity,
                     offset: Int = 0, count: Int, now: Date = Date()) -> [ProgressRow] {
        let calendar = Calendar.current
        guard let currentStart = calendar.dateInterval(of: granularity.component, for: now)?.start else { return [] }
        let starts: [Date] = (offset...(offset + count)).compactMap {
            calendar.date(byAdding: granularity.component, value: -$0, to: currentStart)
        }
        func start(of date: Date) -> Date? { calendar.dateInterval(of: granularity.component, for: date)?.start }

        let salesByPeriod = Dictionary(grouping: sales) { start(of: $0.timestamp) ?? .distantPast }
        let cashByPeriod = Dictionary(grouping: transactions) { start(of: $0.timestamp) ?? .distantPast }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = granularity == .monthly ? "MMM yyyy" : "yyyy"

        func total(_ periodStart: Date) -> Double {
            (salesByPeriod[periodStart] ?? []).reduce(0) { $0 + $1.signedTotal }
        }
        return starts.prefix(count).enumerated().map { index, periodStart in
            let bucketSales = salesByPeriod[periodStart] ?? []
            let cash = cashByPeriod[periodStart] ?? []
            let revenue = total(periodStart)
            let before = total(starts[index + 1])
            return ProgressRow(
                id: periodStart,
                label: formatter.string(from: periodStart),
                sales: revenue,
                bills: bucketSales.filter { !$0.isReturn }.count,
                cashIn: CashflowAnalyticsViewModel.total(cash, .credit),
                cashOut: CashflowAnalyticsViewModel.total(cash, .debit),
                salesChange: before > 0 ? (revenue - before) / before * 100 : nil)
        }
    }

    /// Oldest first, for charts.
    public var chronological: [ProgressRow] { Array(rows.reversed()) }
    public var isEmpty: Bool { rows.allSatisfy { $0.sales == 0 && $0.cashIn == 0 && $0.cashOut == 0 } }

    /// Best period by sales, shown as a headline.
    public var bestRow: ProgressRow? { rows.filter { $0.sales > 0 }.max { $0.sales < $1.sales } }
}
