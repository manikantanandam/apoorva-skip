//
//  ProgressReportsView.swift
//  ApoorvaModules
//
//  Monthly and yearly progress: sales and cashflow charts plus a per-period table with % change.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct ProgressReportsView: View {
    @Bindable var viewModel: ProgressReportsViewModel

    /// Opens the page before this one, as its own screen.
    let onShowEarlier: (_ page: Int, _ granularity: ProgressGranularity) -> Void

    public init(viewModel: ProgressReportsViewModel,
                onShowEarlier: @escaping (_ page: Int, _ granularity: ProgressGranularity) -> Void) {
        self.viewModel = viewModel
        self.onShowEarlier = onShowEarlier
    }

    public var body: some View {
        ScreenScroll {
            if viewModel.page == 0 {
                ManiSegmentedControl(selection: $viewModel.granularity,
                                     options: ProgressGranularity.allCases.map { ($0, $0.rawValue) })
            }
            if viewModel.isLoaded && viewModel.isEmpty {
                ScreenSubtitle(text: "Nothing recorded in this period.")
            } else {
                if let best = viewModel.bestRow {
                    ManiKPITile(title: "Best \(viewModel.granularity == .monthly ? "month" : "year") · \(best.label)",
                                value: Money.format(best.sales), isHighlighted: true)
                }
                ManiBarChartCard(title: "Sales", bars: viewModel.chronological.map { ManiChartDatum($0.label, $0.sales) })
                SectionHeader(title: "Sales by \(viewModel.granularity == .monthly ? "month" : "year")")
                RowsCard {
                    ForEach(viewModel.rows) { row in
                        ManiListRow(title: row.label, subtitle: salesSubtitle(row), value: Money.format(row.sales))
                    }
                }
                if viewModel.showsCashflow {
                    ManiBarChartCard(title: "Net cashflow", bars: viewModel.chronological.map { ManiChartDatum($0.label, $0.net) },
                                     highlightMax: false)
                    SectionHeader(title: "Cashflow by \(viewModel.granularity == .monthly ? "month" : "year")")
                    RowsCard {
                        ForEach(viewModel.rows) { row in
                            ManiListRow(title: row.label,
                                        subtitle: "In \(Money.format(row.cashIn)) · Out \(Money.format(row.cashOut))",
                                        value: Money.format(row.net))
                        }
                    }
                }
            }
            // Outside the empty check so a gap with no data never strands older pages.
            if viewModel.hasEarlier {
                Button("Show earlier \(viewModel.granularity == .monthly ? "months" : "years")") {
                    onShowEarlier(viewModel.page + 1, viewModel.granularity)
                }
            } else if viewModel.isLoaded {
                ScreenSubtitle(text: "No records before \(viewModel.earliestLabel ?? viewModel.rangeTitle).")
            }
        }
        .navigationTitle(viewModel.page == 0 ? "Progress reports" : viewModel.rangeTitle)
        .task { await viewModel.load() }
    }

    private func salesSubtitle(_ row: ProgressRow) -> String {
        var parts = ["\(row.bills) bills", "Avg \(Money.format(row.averageBill))"]
        if let change = row.salesChange {
            parts.append("\(change >= 0 ? "+" : "")\(Int(change.rounded()))% vs previous")
        }
        return parts.joined(separator: " · ")
    }
}
