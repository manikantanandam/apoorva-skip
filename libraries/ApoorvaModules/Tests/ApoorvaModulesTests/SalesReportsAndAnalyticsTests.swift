//
//  SalesReportsAndAnalyticsTests.swift
//  ApoorvaModules
//

import Testing
import Foundation
import ApoorvaModels
@testable import ApoorvaModules

private func makeBill(_ id: String, total: Double, mode: PaymentMode = .cash, daysAgo: Int = 0, staff: String = "u1",
                      isReturn: Bool = false, cancelled: Bool = false) -> Sale {
    var sale = Sale(id: id, staffId: staff, customerPhone: "", customerName: "Cust \(id)",
                    items: [SaleItem(categoryId: "pen", categoryName: "Pen", qty: 1, stickerPrice: total, finalPrice: total, discountType: .percentage)],
                    subtotal: total, overallDiscountPercent: 0, overallDiscountAmount: 0, roundOff: 0, netPayable: total,
                    payments: [mode: total],
                    timestamp: Calendar.current.date(byAdding: .day, value: -daysAgo, to: Date())!,
                    source: "POS", status: cancelled ? "Cancelled" : "Completed", whatsappStatus: "unsent")
    if isReturn { sale.returnOfSaleId = "orig" }
    return sale
}

@MainActor
struct SalesAnalyticsViewModelTests {
    @Test func revenueNetsReturnsAndSkipsCancelled() async {
        let repo = StubSaleRepository()
        repo.sales = [makeBill("1", total: 300), makeBill("2", total: 100, isReturn: true), makeBill("3", total: 500, cancelled: true)]
        let vm = SalesAnalyticsViewModel(saleRepository: repo, memberRepository: StubOrgRepository<Member>())
        await vm.load()
        #expect(vm.metrics.revenue == 200)
        #expect(vm.metrics.billCount == 1)
    }

    @Test func staffSalesUseMemberNames() async {
        let repo = StubSaleRepository()
        repo.sales = [makeBill("1", total: 100), makeBill("2", total: 400, staff: "u2")]
        let vm = SalesAnalyticsViewModel(saleRepository: repo,
                                         memberRepository: StubOrgRepository<Member>([Member(id: "u2", name: "Pooja", role: .cashier)]))
        await vm.load()
        #expect(vm.staffSales.first?.name == "Pooja")
        #expect(vm.topCategories.first?.name == "Pen")
    }

    @Test func trendComparesWithPreviousPeriod() async {
        let repo = StubSaleRepository()
        repo.sales = [makeBill("1", total: 200, daysAgo: 0), makeBill("2", total: 100, daysAgo: 7)]
        let vm = SalesAnalyticsViewModel(saleRepository: repo, memberRepository: StubOrgRepository<Member>())
        await vm.load()
        #expect(vm.trend == "+100%")
        #expect(vm.salesSeries.count == 7)
    }
}

@MainActor
struct SalesReportsViewModelTests {
    private func makeVM(_ sales: [Sale]) -> SalesReportsViewModel {
        let repo = StubSaleRepository()
        repo.sales = sales
        return SalesReportsViewModel(saleRepository: repo, memberRepository: StubOrgRepository<Member>(), shopName: "Shop")
    }

    @Test func dateRangeLimitsBills() async {
        let vm = makeVM([makeBill("1", total: 100, daysAgo: 1), makeBill("2", total: 100, daysAgo: 30)])
        await vm.load()
        #expect(vm.sales.count == 1)
    }

    @Test func quickRangesSetDatesAndHighlight() {
        let vm = makeVM([])
        #expect(vm.activeQuickRange == .last7Days)

        vm.select(.yesterday)
        let calendar = Calendar.current
        let yesterday = calendar.date(byAdding: .day, value: -1, to: Date())!
        #expect(calendar.isDate(vm.from, inSameDayAs: yesterday))
        #expect(calendar.isDate(vm.to, inSameDayAs: yesterday))
        #expect(vm.activeQuickRange == .yesterday)

        vm.select(.lastMonth)
        #expect(calendar.component(.day, from: vm.from) == 1)
        #expect(calendar.component(.month, from: vm.to) == calendar.component(.month, from: vm.from))
        #expect(vm.from < vm.to)

        vm.select(.thisYear)
        #expect(calendar.component(.month, from: vm.from) == 1)
        #expect(calendar.component(.day, from: vm.from) == 1)
        #expect(calendar.isDate(vm.to, inSameDayAs: Date()))

        #expect(!vm.isCustomRange)
        vm.isCustomRange = true
        #expect(vm.activeQuickRange == nil)
        vm.select(.today)
        #expect(!vm.isCustomRange)
        #expect(vm.activeQuickRange == .today)
    }

    @Test func statusAndModeFilters() async {
        let vm = makeVM([makeBill("1", total: 100), makeBill("2", total: 50, mode: .upi),
                         makeBill("3", total: 20, isReturn: true), makeBill("4", total: 70, cancelled: true)])
        await vm.load()
        #expect(vm.filtered.count == 3)
        #expect(vm.total == 130)
        vm.status = .returns
        #expect(vm.filtered.count == 1)
        vm.status = .cancelled
        #expect(vm.filtered.count == 1)
        vm.status = .all
        vm.paymentMode = .upi
        #expect(vm.filtered.map(\.id) == ["2"])
    }

    @Test func searchAndStaffFilters() async {
        let vm = makeVM([makeBill("1", total: 100), makeBill("2", total: 50, staff: "u2")])
        await vm.load()
        vm.staffId = "u2"
        #expect(vm.filtered.map(\.id) == ["2"])
        vm.staffId = nil
        vm.search = "Cust 1"
        #expect(vm.filtered.map(\.id) == ["1"])
    }

    @Test func csvHasHeaderAndOneRowPerBill() async {
        let vm = makeVM([makeBill("1", total: 100), makeBill("2", total: 50)])
        await vm.load()
        #expect(vm.csv().components(separatedBy: "\n").count == 3)
        #expect(vm.pdfLines.count == 6)
    }
}
