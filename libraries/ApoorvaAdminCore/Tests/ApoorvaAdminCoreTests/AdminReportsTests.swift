import Testing
import Foundation
@testable import ApoorvaAdminCore

struct AdminReportsTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int, hour: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private var now: Date { date(12, 10, hour: 12) }

    // MARK: Periods

    @Test func rollingPeriodsEndTomorrowAndCountToday() {
        let interval = AdminReportPeriod.last7Days.interval(now: now, calendar: calendar)
        #expect(interval.start == date(12, 4))
        #expect(interval.end == date(12, 11))
        let previous = AdminReportPeriod.last7Days.previousInterval(now: now, calendar: calendar)
        #expect(previous.start == date(11, 27))
        #expect(previous.end == date(12, 4))
    }

    @Test func monthPeriods() {
        let this = AdminReportPeriod.thisMonth.interval(now: now, calendar: calendar)
        #expect(this.start == date(12, 1) && this.end == date(12, 11))
        let last = AdminReportPeriod.lastMonth.interval(now: now, calendar: calendar)
        #expect(last.start == date(11, 1) && last.end == date(12, 1))
    }

    // MARK: Report

    private func seed() -> InMemoryStore {
        let store = InMemoryStore()
        store.seed("organizations/o1", ["name": "Alpha", "status": "Active", "createdAt": date(3, 1)])
        store.seed("organizations/o2", ["name": "Bravo, \"B\"", "status": "Suspended", "createdAt": date(12, 6)])
        store.seed("organizations/o3", ["name": "Gone", "status": "Active", "isDeleted": true])
        // o1: two bills this week, one the week before, one long ago.
        store.seed("organizations/o1/sales/a", ["timestamp": date(12, 5), "netPayable": 100.0])
        store.seed("organizations/o1/sales/b", ["timestamp": date(12, 9, hour: 23), "netPayable": 50])
        store.seed("organizations/o1/sales/c", ["timestamp": date(11, 30), "netPayable": 40.0])
        store.seed("organizations/o1/sales/d", ["timestamp": date(6, 1), "netPayable": 999.0])
        store.seed("organizations/o2/sales/e", ["timestamp": date(12, 7), "netPayable": 70.0])
        store.seed("users/u1", ["role": "standard"])
        store.seed("users/u2", ["role": "admin"])
        store.seed("users/u3", ["role": "super_admin"])
        store.seed("users/u4", ["name": "no role"])
        return store
    }

    @Test func reportAggregatesPerOrgAndTotals() async throws {
        let service = AdminReportsService(store: seed())
        let report = try await service.platformReport(period: .last7Days, now: now, calendar: calendar)

        #expect(report.rows.map(\.id) == ["o1", "o2"])           // deleted org left out, sorted by name
        let alpha = try #require(report.rows.first)
        #expect(alpha.bills == 2 && alpha.revenue == 150)
        #expect(alpha.previousBills == 1 && alpha.previousRevenue == 40)
        #expect(alpha.revenueChange == 2.75)
        #expect(!alpha.hadError)

        #expect(report.bills == 3 && report.revenue == 220)
        #expect(report.totalOrgs == 2 && report.activeOrgs == 2)
        #expect(report.newOrgs == 1)                                // Bravo created Dec 6
        #expect(Set(report.orgsByStatus.map(\.status)) == ["Active", "Suspended"])
        #expect(report.users.total == 4)
        #expect(report.users.byRole["admin"] == 1)
        #expect(report.users.other == 1)
        #expect(report.queryCount == 9)
        #expect(report.topOrgs(limit: 1).map(\.id) == ["o1"])
    }

    @Test func orgWithNoSalesIsNotActive() async throws {
        let store = seed()
        let report = try await AdminReportsService(store: store)
            .platformReport(period: .last7Days, now: date(1, 15), calendar: calendar)   // nothing sold then
        #expect(report.activeOrgs == 0 && report.bills == 0 && report.revenue == 0)
        #expect(report.revenueChange == nil)
        #expect(report.topOrgs().isEmpty)
    }

    // MARK: CSV

    @Test func csvEscapesAndIncludesEveryOrg() async throws {
        let report = try await AdminReportsService(store: seed())
            .platformReport(period: .last7Days, now: now, calendar: calendar)
        let lines = AdminReportCSV.organizations(report).split(separator: "\n").map(String.init)
        #expect(lines.count == 3)                                   // header + 2 orgs
        #expect(lines[0].hasPrefix("Organization,Org ID,Status"))
        #expect(lines[1].hasPrefix("Alpha,o1,Active,"))
        #expect(lines[1].contains(",2,150.00,1,40.00,275.0,"))
        #expect(lines[2].hasPrefix("\"Bravo, \"\"B\"\"\",o2,Suspended,"))
    }

    // MARK: View model

    @MainActor @Test func viewModelLoadsAndExposesCsv() async {
        let model = ReportsViewModel(service: AdminReportsService(store: seed()))
        #expect(model.report == nil && model.csv == nil)
        await model.load()
        #expect(model.report?.totalOrgs == 2)
        #expect(model.csv?.contains("Alpha") == true)
        #expect(model.errorMessage == nil)
    }
}
