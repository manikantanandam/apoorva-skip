//
//  InventoryReportsView.swift
//  ApoorvaModules
//
//  Inventory reports: item-wise sales and profit, and stock position.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct InventoryReportsView: View {
    @Bindable var viewModel: InventoryReportsViewModel

    public init(viewModel: InventoryReportsViewModel) {
        self.viewModel = viewModel
    }

    public var body: some View {
        ScreenScroll {
            // Seven options are too many for a segmented control.
            Picker("Period", selection: $viewModel.period) {
                ForEach(InventoryReportPeriod.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.menu)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.sm), GridItem(.flexible())], spacing: ManiSpacing.sm) {
                ManiKPITile(title: "Items sold", value: "\(Int(viewModel.totalQuantity))")
                ManiKPITile(title: "Revenue", value: Money.format(viewModel.totalRevenue))
            }
            ManiSegmentedControl(selection: $viewModel.sort, options: InventoryItemSort.allCases.map { ($0, $0.rawValue) })
            if viewModel.itemRows.isEmpty {
                ScreenSubtitle(text: viewModel.isLoaded ? "No item sales in this period." : "Loading…")
            } else {
                RowsCard {
                    ForEach(viewModel.itemRows) { row in
                        ManiListRow(title: row.name, subtitle: subtitle(row), value: Money.format(row.revenue))
                    }
                }
            }
            SectionHeader(title: (viewModel.period == .allTime ? "Never sold" : "Not sold in \(viewModel.period.rawValue.lowercased())")
                          + " · \(Money.format(viewModel.deadStockValue)) at cost")
            if viewModel.deadStock.isEmpty {
                ScreenSubtitle(text: viewModel.isLoaded ? "None." : "Loading…")
            } else {
                RowsCard {
                    ForEach(viewModel.deadStock) { item in
                        ManiListRow(title: item.name, subtitle: "\(item.currentStock) in stock",
                                    value: Money.format(Double(item.currentStock) * (item.costPrice ?? 0)))
                    }
                }
            }
        }
        .navigationTitle("Inventory reports")
        .task { await viewModel.load() }
    }

    private func subtitle(_ row: ItemReportRow) -> String {
        var parts = ["\(Int(row.quantity)) \(row.unit ?? "sold")"]
        if let profit = row.profit { parts.append("Profit \(Money.format(profit))") }
        if let left = row.stockLeft { parts.append("\(left) left") }
        return parts.joined(separator: " · ")
    }
}
