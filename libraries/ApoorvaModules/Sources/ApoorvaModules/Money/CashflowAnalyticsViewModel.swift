//
//  CashflowAnalyticsViewModel.swift
//  ApoorvaModules
//
//  Cashflow analytics: cash in/out/net trend, category and sub-category breakdown, and momentum
//  (is each line speeding up or slowing down).
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository

public enum CashflowAnalyticsRange: String, CaseIterable, Sendable {
    case month = "30 days", quarter = "3 months", half = "6 months", year = "12 months"

    enum Bucket { case day, week, month }

    var bucket: Bucket {
        switch self {
        case .month: .day
        case .quarter: .week
        case .half, .year: .month
        }
    }

    var bucketCount: Int {
        switch self {
        case .month: 30
        case .quarter: 13
        case .half: 6
        case .year: 12
        }
    }

    /// The range and the one before it, for "+12% vs previous".
    func ranges(now: Date = Date()) -> (current: DateInterval, previous: DateInterval) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let end = calendar.date(byAdding: .day, value: 1, to: today)!
        let start: Date
        switch bucket {
        case .day: start = calendar.date(byAdding: .day, value: -(bucketCount - 1), to: today)!
        case .week: start = calendar.date(byAdding: .day, value: -(bucketCount * 7 - 1), to: today)!
        case .month:
            let thisMonth = calendar.dateInterval(of: .month, for: now)!.start
            start = calendar.date(byAdding: .month, value: -(bucketCount - 1), to: thisMonth)!
        }
        let length = end.timeIntervalSince(start)
        return (DateInterval(start: start, end: end), DateInterval(start: start.addingTimeInterval(-length), end: start))
    }

    /// Start of each bucket in the current range, oldest first.
    func bucketStarts(now: Date = Date()) -> [Date] {
        let calendar = Calendar.current
        let start = ranges(now: now).current.start
        let component: Calendar.Component = bucket == .month ? .month : .day
        let step = bucket == .week ? 7 : 1
        return (0..<bucketCount).compactMap { calendar.date(byAdding: component, value: $0 * step, to: start) }
    }
}

public enum CashflowMomentum: Sendable {
    case accelerating, slowing, steady

    public var title: String {
        switch self {
        case .accelerating: "Accelerating"
        case .slowing: "Slowing"
        case .steady: "Steady"
        }
    }

    public var symbol: String {
        switch self {
        case .accelerating: "↗"
        case .slowing: "↘"
        case .steady: "→"
        }
    }
}

public struct CashflowBreakdownRow: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let amount: Double
    public let previousAmount: Double
    public let share: Double
    public let momentum: CashflowMomentum
    public let series: [Double]

    /// Percent change against the previous range, nil when there is nothing to compare with.
    public var change: Double? {
        previousAmount > 0 ? (amount - previousAmount) / previousAmount * 100 : nil
    }
}

@MainActor
@Observable
public final class CashflowAnalyticsViewModel {
    public var range: CashflowAnalyticsRange = .quarter {
        didSet { if range != oldValue { recompute() } }
    }

    public private(set) var isLoaded = false
    private var allTransactions: [CashflowTransaction] = []
    private var current: [CashflowTransaction] = []
    private var previous: [CashflowTransaction] = []

    private let repository: CashflowTransactionRepositoryProtocol

    public init(repository: CashflowTransactionRepositoryProtocol) {
        self.repository = repository
    }

    public func load() async {
        allTransactions = ((try? await repository.getCashflowTransactions()) ?? []).filter {
            !$0.isDeleted && $0.category != .internalTransfer && $0.transactionType != .unknown
        }
        isLoaded = true
        recompute()
    }

    private func recompute() {
        let ranges = range.ranges()
        current = allTransactions.filter { ranges.current.contains($0.timestamp) }
        previous = allTransactions.filter { ranges.previous.contains($0.timestamp) }
    }

    // MARK: Totals

    public var cashIn: Double { Self.total(current, .credit) }
    public var cashOut: Double { Self.total(current, .debit) }
    public var net: Double { cashIn - cashOut }
    public var previousCashIn: Double { Self.total(previous, .credit) }
    public var previousCashOut: Double { Self.total(previous, .debit) }
    public var previousNet: Double { previousCashIn - previousCashOut }
    public var isEmpty: Bool { current.isEmpty }

    public func change(_ value: Double, from base: Double) -> String? {
        guard base != 0 else { return nil }
        let percent = Int(((value - base) / abs(base) * 100).rounded())
        return "\(percent >= 0 ? "+" : "")\(percent)%"
    }

    public var inChange: String? { change(cashIn, from: previousCashIn) }
    public var outChange: String? { change(cashOut, from: previousCashOut) }
    public var netChange: String? { change(net, from: previousNet) }

    // MARK: Series

    public var inSeries: [Double] { Self.series(current, .credit, range: range) }
    public var outSeries: [Double] { Self.series(current, .debit, range: range) }
    public var netSeries: [Double] { zip(inSeries, outSeries).map { $0 - $1 } }

    /// Net per bucket added up, so a rising line means the shop is gaining money overall.
    public var cumulativeNetSeries: [Double] {
        var running = 0.0
        return netSeries.map { running += $0; return running }
    }

    public var inMomentum: CashflowMomentum { Self.momentum(inSeries) }
    public var outMomentum: CashflowMomentum { Self.momentum(outSeries) }
    public var netMomentum: CashflowMomentum { Self.momentum(netSeries) }

    // MARK: Breakdown

    public var cashModeSplit: [(name: String, amount: Double)] {
        let cash = current.filter { $0.paymentMode == .cash }.reduce(0) { $0 + $1.amount }
        let upi = current.filter { $0.paymentMode == .upi }.reduce(0) { $0 + $1.amount }
        return [("Cash", cash), ("UPI", upi)].filter { $0.1 > 0 }.map { (name: $0.0, amount: $0.1) }
    }

    public func categoryRows(_ type: CashflowTransaction.TransactionType) -> [CashflowBreakdownRow] {
        rows(type) { $0.category.rawValue }
    }

    /// Sub-categories across every category, labelled "Category · Sub" when a name repeats across categories.
    public func subCategoryRows(_ type: CashflowTransaction.TransactionType) -> [CashflowBreakdownRow] {
        rows(type) { transaction in
            guard let sub = transaction.subCategory else { return "\(transaction.category.rawValue) · Other" }
            return "\(transaction.category.rawValue) · \(sub.rawValue)"
        }
    }

    private func rows(_ type: CashflowTransaction.TransactionType, key: (CashflowTransaction) -> String) -> [CashflowBreakdownRow] {
        let currentOfType = current.filter { $0.transactionType == type }
        let total = currentOfType.reduce(0) { $0 + $1.amount }
        let previousByKey = Dictionary(grouping: previous.filter { $0.transactionType == type }, by: key)
        return Dictionary(grouping: currentOfType, by: key).map { name, group in
            CashflowBreakdownRow(
                name: name,
                amount: group.reduce(0) { $0 + $1.amount },
                previousAmount: (previousByKey[name] ?? []).reduce(0) { $0 + $1.amount },
                share: total > 0 ? group.reduce(0) { $0 + $1.amount } / total : 0,
                momentum: Self.momentum(Self.series(group, type, range: range)),
                series: Self.series(group, type, range: range))
        }
        .sorted { $0.amount > $1.amount }
    }

    // MARK: Pure helpers

    static func total(_ transactions: [CashflowTransaction], _ type: CashflowTransaction.TransactionType) -> Double {
        transactions.filter { $0.transactionType == type }.reduce(0) { $0 + $1.amount }
    }

    static func series(_ transactions: [CashflowTransaction], _ type: CashflowTransaction.TransactionType,
                       range: CashflowAnalyticsRange, now: Date = Date()) -> [Double] {
        let starts = range.bucketStarts(now: now)
        var values = [Double](repeating: 0, count: starts.count)
        for transaction in transactions where transaction.transactionType == type {
            guard let index = starts.lastIndex(where: { $0 <= transaction.timestamp }) else { continue }
            values[index] += transaction.amount
        }
        return values
    }

    /// Compares the average of the recent half of the buckets with the earlier half. Beyond ±10% counts as a move.
    static func momentum(_ values: [Double]) -> CashflowMomentum {
        guard values.count >= 4 else { return .steady }
        let half = values.count / 2
        let earlier = values.prefix(half).reduce(0, +) / Double(half)
        let recent = values.suffix(half).reduce(0, +) / Double(half)
        let base = max(abs(earlier), 1)
        let delta = (recent - earlier) / base
        if delta >= 0.1 { return .accelerating }
        if delta <= -0.1 { return .slowing }
        return .steady
    }
}
