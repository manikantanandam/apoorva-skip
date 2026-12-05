//
//  InsightsFeatureScreens.swift
//  ApoorvaModules
//
//  Stock, cashflow, suppliers and people tabs of Insights.
//

import SwiftUI
import ApoorvaModels
import ManiSwiftUIComponents

extension InsightsView {
    // MARK: Stock

    var stock: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.lg) {
            grid {
                ManiKPITile(title: "Stock at cost", value: Money.format(viewModel.stockValueAtCost), isHighlighted: true)
                ManiKPITile(title: "Stock at selling", value: Money.format(viewModel.stockValueAtSell))
                ManiKPITile(title: "Low stock", value: "\(viewModel.lowStockItems.count)")
                ManiKPITile(title: "Out of stock", value: "\(viewModel.outOfStockItems.count)")
            }
            if !viewModel.stockByCategory.isEmpty {
                ManiBarChartCard(title: "Stock value by category", bars: viewModel.stockByCategory.map { ManiChartDatum($0.name, $0.amount) })
            }
            SectionHeader(title: "Running low")
            if viewModel.lowStockItems.isEmpty {
                ScreenSubtitle(text: "Nothing is running low.")
            } else {
                RowsCard {
                    ForEach(Array(viewModel.lowStockItems.prefix(8))) { item in
                        ManiListRow(title: item.name, subtitle: "\(item.currentStock) left", status: ("Low", .warning))
                    }
                }
            }
        }
    }

    // MARK: Cashflow

    var cashflow: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.lg) {
            ManiLineChartCard(title: "Net cash · \(Money.format(viewModel.cashIn - viewModel.cashOut))", caption: nil,
                              values: viewModel.cashNetSeries)
            grid {
                ManiKPITile(title: "Cash in", value: Money.format(viewModel.cashIn))
                ManiKPITile(title: "Cash out", value: Money.format(viewModel.cashOut))
                ManiKPITile(title: "Expenses", value: Money.format(metrics.expenseTotal))
                ManiKPITile(title: "Day-close gap", value: Money.format(viewModel.cashDifference),
                            isHighlighted: abs(viewModel.cashDifference) > 0.5)
            }
            if !viewModel.expensesByCategory.isEmpty {
                ManiBarChartCard(title: "Expenses by category", bars: viewModel.expensesByCategory.map { ManiChartDatum($0.name, $0.amount) },
                                 highlightMax: false)
            }
            SectionHeader(title: "Day closes")
            if viewModel.periodDayCloses.isEmpty {
                ScreenSubtitle(text: "No day closed in this period.")
            } else {
                RowsCard {
                    ForEach(Array(viewModel.periodDayCloses.prefix(7))) { close in
                        ManiListRow(title: close.date.formatted(date: .abbreviated, time: .omitted),
                                    subtitle: "Counted \(Money.format(close.countedCash))",
                                    value: Money.format(close.difference),
                                    status: abs(close.difference) > 0.5 ? ("Mismatch", .warning) : ("Matched", .neutral))
                    }
                }
            }
        }
    }

    // MARK: Suppliers

    var suppliers: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.lg) {
            grid {
                ManiKPITile(title: "Purchases", value: Money.format(viewModel.purchaseTotal))
                ManiKPITile(title: "Purchase bills", value: "\(viewModel.purchaseBillCount)")
                ManiKPITile(title: "You owe", value: Money.format(viewModel.totalOwedToSuppliers),
                            isHighlighted: viewModel.totalOwedToSuppliers > 0)
                ManiKPITile(title: "Suppliers", value: "\(viewModel.suppliers.count)")
            }
            SectionHeader(title: "Top suppliers")
            if viewModel.topSuppliers.isEmpty {
                ScreenSubtitle(text: "No purchases in this period.")
            } else {
                RowsCard {
                    ForEach(viewModel.topSuppliers, id: \.name) { supplier in
                        ManiListRow(title: supplier.name, subtitle: "\(supplier.bills) bills", value: Money.format(supplier.amount))
                    }
                }
            }
            if !viewModel.supplierDues.isEmpty {
                ManiBarChartCard(title: "Owed by supplier", bars: viewModel.supplierDues.map { ManiChartDatum($0.name, $0.amount) },
                                 highlightMax: false)
            }
        }
    }

    // MARK: People

    var people: some View {
        VStack(alignment: .leading, spacing: ManiSpacing.lg) {
            grid {
                ManiKPITile(title: "Present", value: "\(viewModel.attendanceCount(.present))")
                ManiKPITile(title: "Absent", value: "\(viewModel.attendanceCount(.absent))")
                ManiKPITile(title: "Salary paid", value: Money.format(viewModel.salaryPaid))
                ManiKPITile(title: "Advances", value: Money.format(viewModel.advancesGiven))
            }
            SectionHeader(title: "Days worked")
            if viewModel.attendanceByMember.isEmpty {
                ScreenSubtitle(text: "No attendance marked in this period.")
            } else {
                RowsCard {
                    ForEach(viewModel.attendanceByMember, id: \.name) { member in
                        ManiListRow(title: member.name, subtitle: "Present or half days", value: String(format: "%.1f", member.days))
                    }
                }
            }
        }
    }
}
