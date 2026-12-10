//
//  SalesAnalyticsView.swift
//  ApoorvaModules
//
//  Sales analytics: trend, payment mix, top items and categories, staff sales.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct SalesAnalyticsView: View {
    @Bindable var viewModel: SalesAnalyticsViewModel

    public init(viewModel: SalesAnalyticsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        let metrics = viewModel.metrics
        ScreenScroll {
            ManiSegmentedControl(selection: $viewModel.period, options: InsightsPeriod.allCases.map { ($0, $0.rawValue) })
            ManiLineChartCard(title: "Sales · \(Money.format(metrics.revenue))", caption: viewModel.trend.map { "\($0) vs previous" },
                              values: viewModel.salesSeries)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.sm), GridItem(.flexible())], spacing: ManiSpacing.sm) {
                ManiKPITile(title: "Bills", value: "\(metrics.billCount)")
                ManiKPITile(title: "Avg bill", value: Money.format(metrics.averageBill))
            }
            let modes = [PaymentMode.upi, .cash, .card, .credit].compactMap { mode in
                (metrics.byMode[mode] ?? 0) > 0 ? ManiSplitSegment(mode.title, metrics.byMode[mode] ?? 0) : nil
            }
            if !modes.isEmpty { ManiSplitBarCard(title: "Payment modes", segments: modes) }
            if !viewModel.topCategories.isEmpty {
                ManiBarChartCard(title: "Top categories", bars: viewModel.topCategories.map { ManiChartDatum($0.name, $0.amount) })
            }
            SectionHeader(title: "Top items")
            if viewModel.topItems.isEmpty {
                ScreenSubtitle(text: "No sales in this period.")
            } else {
                RowsCard {
                    ForEach(viewModel.topItems, id: \.id) { item in
                        ManiListRow(title: item.name, subtitle: "\(Int(item.quantity)) sold", value: Money.format(item.amount))
                    }
                }
            }
            SectionHeader(title: "Sales by staff")
            if viewModel.staffSales.isEmpty {
                ScreenSubtitle(text: "No sales in this period.")
            } else {
                RowsCard {
                    ForEach(viewModel.staffSales, id: \.id) { staff in
                        ManiListRow(title: staff.name, subtitle: "\(staff.bills) bills", value: Money.format(staff.amount))
                    }
                }
            }
        }
        .navigationTitle("Sales analytics")
        .task { await viewModel.load() }
    }
}
