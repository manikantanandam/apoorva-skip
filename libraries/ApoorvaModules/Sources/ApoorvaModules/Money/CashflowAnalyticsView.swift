//
//  CashflowAnalyticsView.swift
//  ApoorvaModules
//
//  Cashflow analytics: in/out/net with trend and momentum, category and sub-category breakdown.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct CashflowAnalyticsView: View {
    @Bindable var viewModel: CashflowAnalyticsViewModel

    public init(viewModel: CashflowAnalyticsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScreenScroll {
            ManiSegmentedControl(selection: $viewModel.range, options: CashflowAnalyticsRange.allCases.map { ($0, $0.rawValue) })
            if viewModel.isLoaded && viewModel.isEmpty {
                ScreenSubtitle(text: "No cashflow entries in this period.")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.sm), GridItem(.flexible())], spacing: ManiSpacing.sm) {
                    ManiKPITile(title: tileTitle("Cash in", viewModel.inChange), value: Money.format(viewModel.cashIn))
                    ManiKPITile(title: tileTitle("Cash out", viewModel.outChange), value: Money.format(viewModel.cashOut))
                    ManiKPITile(title: tileTitle("Net", viewModel.netChange), value: Money.format(viewModel.net), isHighlighted: true)
                    ManiKPITile(title: "Previous net", value: Money.format(viewModel.previousNet))
                }
                ManiLineChartCard(title: "Net position", caption: "\(viewModel.netMomentum.symbol) Net \(viewModel.netMomentum.title.lowercased())",
                                  values: viewModel.cumulativeNetSeries)
                ManiLineChartCard(title: "Cash in", caption: "\(viewModel.inMomentum.symbol) \(viewModel.inMomentum.title)",
                                  values: viewModel.inSeries)
                ManiLineChartCard(title: "Cash out", caption: "\(viewModel.outMomentum.symbol) \(viewModel.outMomentum.title)",
                                  values: viewModel.outSeries)
                let modes = viewModel.cashModeSplit.map { ManiSplitSegment($0.name, $0.amount) }
                if !modes.isEmpty { ManiSplitBarCard(title: "Cash vs UPI", segments: modes) }
                breakdown(title: "Cash out by category", rows: viewModel.categoryRows(.debit))
                breakdown(title: "Cash out by sub-category", rows: viewModel.subCategoryRows(.debit), limit: 8)
                breakdown(title: "Cash in by category", rows: viewModel.categoryRows(.credit))
                breakdown(title: "Cash in by sub-category", rows: viewModel.subCategoryRows(.credit), limit: 8)
            }
        }
        .navigationTitle("Cashflow analytics")
        .task { await viewModel.load() }
    }

    private func tileTitle(_ title: String, _ change: String?) -> String {
        change.map { "\(title) · \($0)" } ?? title
    }

    @ViewBuilder
    private func breakdown(title: String, rows: [CashflowBreakdownRow], limit: Int = 10) -> some View {
        if !rows.isEmpty {
            SectionHeader(title: title)
            RowsCard {
                ForEach(Array(rows.prefix(limit))) { row in
                    ManiListRow(title: row.name, subtitle: subtitle(for: row), value: Money.format(row.amount))
                }
            }
        }
    }

    private func subtitle(for row: CashflowBreakdownRow) -> String {
        var parts = ["\(Int((row.share * 100).rounded()))%", "\(row.momentum.symbol) \(row.momentum.title)"]
        if let change = row.change {
            parts.append("\(change >= 0 ? "+" : "")\(Int(change.rounded()))% vs previous")
        }
        return parts.joined(separator: " · ")
    }
}
