//
//  SalesReportsView.swift
//  ApoorvaModules
//
//  Sales report: date range, filters, bill list, totals, CSV / PDF export.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

public struct SalesReportsView: View {
    @Environment(\.maniTheme) var theme
    @Bindable var viewModel: SalesReportsViewModel
    @State var exportURL: URL?
    private let canExport: Bool

    public init(viewModel: SalesReportsViewModel, canExport: Bool) {
        self.viewModel = viewModel
        self.canExport = canExport
    }

    public var body: some View {
        ScreenScroll {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ForEach(SalesReportsViewModel.QuickRange.allCases, id: \.self) { range in
                        ManiChip(range.rawValue, isSelected: viewModel.activeQuickRange == range) { viewModel.select(range) }
                    }
                    ManiChip("Custom", isSelected: viewModel.isCustomRange) { viewModel.isCustomRange = true }
                }
            }
            if viewModel.isCustomRange {
                DatePicker("From", selection: $viewModel.from, displayedComponents: .date)
                DatePicker("To", selection: $viewModel.to, displayedComponents: .date)
            }
            ManiSearchField(text: $viewModel.search, placeholder: "Bill number, customer or phone")
            ManiSegmentedControl(selection: $viewModel.status,
                                 options: SalesReportsViewModel.StatusFilter.allCases.map { ($0, $0.rawValue) })
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ManiChip("Any mode", isSelected: viewModel.paymentMode == nil) { viewModel.paymentMode = nil }
                    ForEach(PaymentMode.allCases, id: \.self) { mode in
                        ManiChip(mode.title, isSelected: viewModel.paymentMode == mode) { viewModel.paymentMode = mode }
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ManiSpacing.sm) {
                    ManiChip("All staff", isSelected: viewModel.staffId == nil) { viewModel.staffId = nil }
                    ForEach(viewModel.members, id: \.id) { member in
                        ManiChip(member.name, isSelected: viewModel.staffId == member.id) { viewModel.staffId = member.id }
                    }
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: ManiSpacing.sm), GridItem(.flexible())], spacing: ManiSpacing.sm) {
                ManiKPITile(title: "Bills", value: "\(viewModel.billCount)")
                ManiKPITile(title: "Total", value: Money.format(viewModel.total), isHighlighted: true)
            }
            if viewModel.filtered.isEmpty {
                ScreenSubtitle(text: "No bills match these filters.")
            } else {
                RowsCard {
                    ForEach(viewModel.filtered, id: \.id) { sale in
                        ManiListRow(title: "\(sale.displayNumber) · \(sale.customerName.isEmpty ? "Walk-in" : sale.customerName)",
                                    subtitle: "\(sale.timestamp.dayKey) · \(viewModel.memberName(sale.staffId))",
                                    value: sale.isCancelled ? "Cancelled" : Money.format(sale.signedTotal))
                    }
                }
            }
            if canExport {
                ManiButton("Export CSV", icon: .download, kind: .outline) { exportURL = viewModel.csvFile() }
                ManiButton("Export PDF", icon: .download, kind: .outline) { exportURL = viewModel.pdfFile() }
            }
        }
        .navigationTitle("Sales reports")
        .sheet(item: $exportURL) { url in
            ShareSheet(activityItems: [url]).presentationDetents([.medium, .large])
        }
        .task { await viewModel.load() }
        .onChange(of: viewModel.from) { _, _ in Task { await viewModel.load() } }
        .onChange(of: viewModel.to) { _, _ in Task { await viewModel.load() } }
    }
}
