//
//  AdminReportsService.swift
//  ApoorvaAdminCore
//

import Foundation
import ApoorvaServices

public enum AdminReportPeriod: String, CaseIterable, Identifiable, Sendable {
    case last7Days = "Last 7 days"
    case last30Days = "Last 30 days"
    case last90Days = "Last 90 days"
    case thisMonth = "This month"
    case lastMonth = "Last month"

    public var id: String { rawValue }

    /// Half-open `[start, end)` in the calendar's time zone.
    public func interval(now: Date, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now
        func days(_ count: Int) -> (Date, Date) {
            (calendar.date(byAdding: .day, value: -(count - 1), to: today) ?? today, tomorrow)
        }
        func monthStart(_ offset: Int) -> Date {
            let start = calendar.dateInterval(of: .month, for: now)?.start ?? today
            return calendar.date(byAdding: .month, value: offset, to: start) ?? start
        }
        switch self {
        case .last7Days: return days(7)
        case .last30Days: return days(30)
        case .last90Days: return days(90)
        case .thisMonth: return (monthStart(0), tomorrow)
        case .lastMonth: return (monthStart(-1), monthStart(0))
        }
    }

    /// The equally long span immediately before, for "vs previous period".
    public func previousInterval(now: Date, calendar: Calendar = .current) -> (start: Date, end: Date) {
        let current = interval(now: now, calendar: calendar)
        let length = current.end.timeIntervalSince(current.start)
        return (current.start.addingTimeInterval(-length), current.start)
    }
}

public struct AdminOrgReportRow: Identifiable, Sendable, Equatable {
    public let id: String
    public let name: String
    /// The stored status text, e.g. `Active`.
    public let status: String
    public let createdAt: Date?
    public let bills: Int
    public let revenue: Double
    public let previousBills: Int
    public let previousRevenue: Double
    /// The sales query failed (e.g. permissions), so the numbers above are zeros, not real.
    public let hadError: Bool

    /// nil when there was no revenue before to compare with.
    public var revenueChange: Double? {
        previousRevenue > 0 ? (revenue - previousRevenue) / previousRevenue : nil
    }
}

public struct AdminStatusCount: Identifiable, Sendable, Equatable {
    public let status: String
    public let count: Int
    public var id: String { status }
}

public struct AdminUserCounts: Sendable, Equatable {
    public let total: Int
    public let byRole: [String: Int]
    /// Users whose role isn't one of the known ones (missing or legacy values).
    public var other: Int { max(0, total - byRole.values.reduce(0, +)) }
}

/// App-wide numbers for one period, built from server-side aggregations (no sale documents are downloaded).
public struct AdminPlatformReport: Sendable, Equatable {
    public let period: AdminReportPeriod
    public let start: Date
    public let end: Date
    public let generatedAt: Date
    public let rows: [AdminOrgReportRow]
    public let orgsByStatus: [AdminStatusCount]
    public let newOrgs: Int
    public let users: AdminUserCounts
    /// Aggregation queries run to build this report.
    public let queryCount: Int

    public var totalOrgs: Int { rows.count }
    public var activeOrgs: Int { rows.filter { $0.bills > 0 }.count }
    public var failedOrgs: Int { rows.filter(\.hadError).count }
    public var bills: Int { rows.reduce(0) { $0 + $1.bills } }
    public var revenue: Double { rows.reduce(0) { $0 + $1.revenue } }
    public var previousBills: Int { rows.reduce(0) { $0 + $1.previousBills } }
    public var previousRevenue: Double { rows.reduce(0) { $0 + $1.previousRevenue } }
    public var revenueChange: Double? { previousRevenue > 0 ? (revenue - previousRevenue) / previousRevenue : nil }

    public func topOrgs(limit: Int = 10) -> [AdminOrgReportRow] {
        Array(rows.filter { $0.revenue > 0 }.sorted { $0.revenue > $1.revenue }.prefix(limit))
    }
}

public final class AdminReportsService: Sendable {
    /// Sales aggregations in flight at once.
    static let concurrency = 8
    /// Roles counted separately; anything else lands in `other`.
    static let roles = ["standard", "admin", "manager", "super_admin"]

    private let store: FirestoreStoring

    public init(store: FirestoreStoring) {
        self.store = store
    }

    /// Bills include cancelled ones: telling them apart needs a composite index, so revenue here is gross.
    public func platformReport(period: AdminReportPeriod, now: Date = Date(),
                               calendar: Calendar = .current) async throws -> AdminPlatformReport {
        let current = period.interval(now: now, calendar: calendar)
        let previous = period.previousInterval(now: now, calendar: calendar)

        let orgs = try await store.getDocuments(collection: "organizations", query: .all)
            .map(AdminOrgSummary.init(document:))
            .filter { !$0.isDeleted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        var rows: [AdminOrgReportRow] = []
        for chunk in stride(from: 0, to: orgs.count, by: Self.concurrency).map({ Array(orgs[$0..<min($0 + Self.concurrency, orgs.count)]) }) {
            let chunkRows = await withTaskGroup(of: AdminOrgReportRow.self) { group in
                for org in chunk {
                    group.addTask { await self.row(for: org, current: current, previous: previous) }
                }
                var collected: [AdminOrgReportRow] = []
                for await row in group { collected.append(row) }
                return collected
            }
            rows.append(contentsOf: chunkRows)
        }
        rows.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }

        let statusCounts = Dictionary(grouping: orgs, by: { $0.rawStatus.isEmpty ? "Unknown" : $0.rawStatus })
            .map { AdminStatusCount(status: $0.key, count: $0.value.count) }
            .sorted { $0.count > $1.count }
        let newOrgs = orgs.filter { org in
            guard let created = org.createdAt else { return false }
            return created >= current.start && created < current.end
        }.count

        return AdminPlatformReport(
            period: period, start: current.start, end: current.end, generatedAt: now, rows: rows,
            orgsByStatus: statusCounts, newOrgs: newOrgs, users: try await userCounts(),
            queryCount: 2 * orgs.count + 1 + Self.roles.count)
    }

    // MARK: Private

    private func row(for org: AdminOrgSummary, current: (start: Date, end: Date),
                     previous: (start: Date, end: Date)) async -> AdminOrgReportRow {
        do {
            async let now = sales(orgId: org.id, interval: current)
            async let before = sales(orgId: org.id, interval: previous)
            let (currentTotals, previousTotals) = try await (now, before)
            return AdminOrgReportRow(id: org.id, name: org.name, status: org.rawStatus, createdAt: org.createdAt,
                                     bills: currentTotals.count, revenue: currentTotals.sums["netPayable"] ?? 0,
                                     previousBills: previousTotals.count,
                                     previousRevenue: previousTotals.sums["netPayable"] ?? 0, hadError: false)
        } catch {
            return AdminOrgReportRow(id: org.id, name: org.name, status: org.rawStatus, createdAt: org.createdAt,
                                     bills: 0, revenue: 0, previousBills: 0, previousRevenue: 0, hadError: true)
        }
    }

    private func sales(orgId: String, interval: (start: Date, end: Date)) async throws -> StoreAggregate {
        try await store.aggregate(
            collection: "organizations/\(orgId)/sales",
            query: StoreQuery(conditions: [.dateRange(field: "timestamp", from: interval.start, to: interval.end)]),
            sumFields: ["netPayable"])
    }

    private func userCounts() async throws -> AdminUserCounts {
        let total = try await store.aggregate(collection: "users", query: .all, sumFields: []).count
        var byRole: [String: Int] = [:]
        for role in Self.roles {
            byRole[role] = try await store.aggregate(
                collection: "users", query: StoreQuery(conditions: [.equalsString(field: "role", value: role)]),
                sumFields: []).count
        }
        return AdminUserCounts(total: total, byRole: byRole)
    }
}

public enum AdminReportCSV {
    /// One line per organization, ready for a spreadsheet. Revenue is gross (cancelled bills included).
    public static func organizations(_ report: AdminPlatformReport) -> String {
        let formatter = ISO8601DateFormatter()
        var lines = ["Organization,Org ID,Status,Created,Bills,Revenue,Previous bills,Previous revenue,Revenue change %,Note"]
        for row in report.rows {
            let change = row.revenueChange.map { String(format: "%.1f", $0 * 100) } ?? ""
            lines.append([
                row.name, row.id, row.status, row.createdAt.map(formatter.string(from:)) ?? "",
                String(row.bills), String(format: "%.2f", row.revenue), String(row.previousBills),
                String(format: "%.2f", row.previousRevenue), change, row.hadError ? "query failed" : ""
            ].map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
