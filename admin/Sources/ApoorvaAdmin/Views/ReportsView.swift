//
//  ReportsView.swift
//  ApoorvaAdmin
//

import SwiftUI
import Charts
import UniformTypeIdentifiers
import ApoorvaAdminCore

struct ReportsView: View {
    @State var model: ReportsViewModel
    @State private var isExporting = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                controls
                ErrorBanner(message: model.errorMessage)
                if let report = model.report {
                    if report.failedOrgs > 0 {
                        Label("\(report.failedOrgs) organization(s) couldn't be read, so they show zeros. "
                              + "Check permissions for their sales.", systemImage: "exclamationmark.triangle")
                            .font(.callout).foregroundStyle(.orange)
                    }
                    cards(report)
                    TopOrgsChart(rows: report.topOrgs())
                    OrgTable(rows: report.rows)
                    footer(report)
                } else if model.isLoading {
                    ProgressView("Counting…").frame(maxWidth: .infinity, minHeight: 200)
                }
            }
            .padding(20)
        }
        .navigationTitle("Reports")
        .task { await model.load() }
        .fileExporter(isPresented: $isExporting, document: CSVDocument(text: model.csv ?? ""),
                      contentType: .commaSeparatedText,
                      defaultFilename: "apoorva-organizations-\(model.period.rawValue.lowercased().replacingOccurrences(of: " ", with: "-"))") { _ in }
    }

    private var controls: some View {
        HStack {
            Picker("Period", selection: $model.period) {
                ForEach(AdminReportPeriod.allCases) { Text($0.rawValue).tag($0) }
            }
            .frame(maxWidth: 260)
            .onChange(of: model.period) { _, _ in Task { await model.load() } }
            Button("Refresh", systemImage: "arrow.clockwise") { Task { await model.load() } }
                .disabled(model.isLoading)
            if model.isLoading { ProgressView().controlSize(.small) }
            Spacer()
            Button("Export CSV…", systemImage: "square.and.arrow.up") { isExporting = true }
                .disabled(model.report == nil)
        }
    }

    private func cards(_ report: AdminPlatformReport) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 12)], spacing: 12) {
            StatCard(title: "Revenue", value: Money.text(report.revenue),
                     detail: Money.change(report.revenueChange, previous: "vs previous period"))
            StatCard(title: "Bills", value: report.bills.formatted(),
                     detail: "\(report.previousBills.formatted()) in previous period")
            StatCard(title: "Active organizations", value: "\(report.activeOrgs) of \(report.totalOrgs)",
                     detail: "with at least one bill")
            StatCard(title: "New organizations", value: report.newOrgs.formatted(), detail: "created in period")
            StatCard(title: "Users", value: report.users.total.formatted(),
                     detail: "\(report.users.byRole["admin"] ?? 0) admin · \(report.users.byRole["super_admin"] ?? 0) super admin")
        }
    }

    private func footer(_ report: AdminPlatformReport) -> some View {
        Text("Revenue is gross: cancelled bills are included. "
             + "\(report.queryCount) aggregation queries · generated \(report.generatedAt.formatted(date: .abbreviated, time: .shortened)).")
            .font(.caption).foregroundStyle(.secondary)
    }
}

private struct StatCard: View {
    let title: String
    let value: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.bold()).lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 10))
    }
}

/// Single series, so no legend: the heading names it. Bars are thin with rounded data-ends, the grid is recessive,
/// and the per-organization table below carries every number.
private struct TopOrgsChart: View {
    let rows: [AdminOrgReportRow]
    @State private var selectedName: String?

    private var selected: AdminOrgReportRow? { rows.first { $0.name == selectedName } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Top organizations by revenue").font(.headline)
            if rows.isEmpty {
                Text("No revenue in this period.").foregroundStyle(.secondary)
            } else {
                Text(selected.map { "\($0.name): \(Money.text($0.revenue)) · \($0.bills) bills" } ?? "Hover a bar for details")
                    .font(.caption).foregroundStyle(.secondary)
                Chart(rows) { row in
                    BarMark(x: .value("Revenue", row.revenue), y: .value("Organization", row.name), height: .fixed(16))
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                        .foregroundStyle(row.name == selectedName || selectedName == nil ? Color.accentColor : Color.accentColor.opacity(0.35))
                }
                .chartYSelection(value: $selectedName)
                .chartXAxis {
                    AxisMarks { value in
                        AxisGridLine().foregroundStyle(.quaternary)
                        AxisValueLabel {
                            if let amount = value.as(Double.self) { Text(Money.compact(amount)) }
                        }
                    }
                }
                .frame(height: CGFloat(rows.count) * 30 + 40)
            }
        }
    }
}

private struct OrgTable: View {
    let rows: [AdminOrgReportRow]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("All organizations").font(.headline)
            Table(rows) {
                TableColumn("Organization", value: \.name)
                TableColumn("Status") { Text($0.status.isEmpty ? "—" : $0.status) }.width(90)
                TableColumn("Bills") { Text($0.bills.formatted()).monospacedDigit() }.width(70)
                TableColumn("Revenue") { Text($0.hadError ? "—" : Money.text($0.revenue)).monospacedDigit() }.width(120)
                TableColumn("vs previous") { Text($0.hadError ? "query failed" : Money.change($0.revenueChange, previous: "")) }
                    .width(110)
            }
            .frame(height: min(CGFloat(rows.count) * 28 + 40, 460))
        }
    }
}

private enum Money {
    static func text(_ value: Double) -> String {
        value.formatted(.currency(code: "INR").precision(.fractionLength(0)).locale(Locale(identifier: "en_IN")))
    }

    static func compact(_ value: Double) -> String {
        value.formatted(.number.notation(.compactName))
    }

    static func change(_ value: Double?, previous label: String) -> String {
        guard let value else { return "no earlier revenue" }
        let percent = (abs(value) * 100).formatted(.number.precision(.fractionLength(0)))
        return "\(value >= 0 ? "▲" : "▼") \(percent)% \(label)".trimmingCharacters(in: .whitespaces)
    }
}

struct CSVDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.commaSeparatedText]
    let text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = configuration.file.regularFileContents.map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
