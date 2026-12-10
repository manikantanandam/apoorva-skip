//
//  SalesReportsViewModel.swift
//  ApoorvaModules
//
//  Bill-level sales report: custom date range, filters, totals, CSV and PDF export.
//

import Foundation
import SkipFuse
import Observation
import ApoorvaModels
import ApoorvaRepository
#if canImport(UIKit) && !SKIP
import UIKit
#endif

@MainActor
@Observable
public final class SalesReportsViewModel {
    public enum StatusFilter: String, CaseIterable, Sendable {
        case all = "All", sales = "Sales", returns = "Returns", cancelled = "Cancelled"
    }

    public var from: Date = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? Date()
    public var to: Date = Date()
    public var staffId: String?
    public var paymentMode: PaymentMode?
    public var status: StatusFilter = .all
    public var search: String = ""

    public private(set) var sales: [Sale] = []
    public private(set) var members: [Member] = []

    private let saleRepository: SaleRepositoryProtocol
    private let memberRepository: any OrgCollectionRepositoryProtocol<Member>
    public let shopName: String

    public init(saleRepository: SaleRepositoryProtocol, memberRepository: any OrgCollectionRepositoryProtocol<Member>, shopName: String) {
        self.saleRepository = saleRepository
        self.memberRepository = memberRepository
        self.shopName = shopName
    }

    public func load() async {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: from)
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: to)) ?? to
        sales = ((try? await saleRepository.getSales(from: start, to: end)) ?? [])
            .filter { !$0.isDeleted && $0.timestamp < end }
            .sorted { $0.timestamp > $1.timestamp }
        members = (try? await memberRepository.all()) ?? []
    }

    public func memberName(_ id: String) -> String {
        members.first { $0.id == id }?.name ?? (id.isEmpty ? "Unknown" : "Staff")
    }

    // MARK: Filtered data

    public var filtered: [Sale] {
        let query = search.trimmingCharacters(in: .whitespaces)
        return sales.filter { sale in
            switch status {
            case .all: if sale.isCancelled { return false }
            case .sales: if sale.isCancelled || sale.isReturn { return false }
            case .returns: if sale.isCancelled || !sale.isReturn { return false }
            case .cancelled: if !sale.isCancelled { return false }
            }
            if let staffId, sale.staffId != staffId { return false }
            if let paymentMode, (sale.payments[paymentMode] ?? 0) <= 0 { return false }
            if !query.isEmpty {
                return sale.displayNumber.localizedCaseInsensitiveContains(query)
                    || sale.customerName.localizedCaseInsensitiveContains(query)
                    || sale.customerPhone.contains(query)
            }
            return true
        }
    }

    public var billCount: Int { filtered.filter { !$0.isReturn && !$0.isCancelled }.count }
    public var total: Double { filtered.filter { !$0.isCancelled }.reduce(0) { $0 + $1.signedTotal } }
    public func total(for mode: PaymentMode) -> Double { filtered.filter { !$0.isCancelled }.reduce(0) { $0 + $1.paid(mode) } }

    // MARK: Export

    private func row(_ fields: [String]) -> String {
        fields.map { $0.contains(",") || $0.contains("\"") ? "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" : $0 }
            .joined(separator: ",")
    }

    private func number(_ value: Double) -> String { String(format: "%.2f", value) }

    public func csv() -> String {
        let header = row(["Date", "Bill", "Customer", "Staff", "Type", "Cash", "UPI", "Card", "Credit", "Total"])
        let lines = filtered.map { sale in
            row([sale.timestamp.dayKey, sale.displayNumber, sale.customerName, memberName(sale.staffId),
                 sale.isCancelled ? "Cancelled" : (sale.isReturn ? "Return" : "Sale")]
                + PaymentMode.allCases.map { number(sale.paid($0)) } + [number(sale.signedTotal)])
        }
        return ([header] + lines).joined(separator: "\n")
    }

    private var fileStem: String { "Sales-report-\(from.dayKey)-to-\(to.dayKey)" }

    public func csvFile() -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileStem).csv")
        return (try? csv().write(to: url, atomically: true, encoding: .utf8)) != nil ? url : nil
    }

    /// Plain-text lines printed on the PDF, one per bill after a short summary.
    public var pdfLines: [String] {
        var lines = ["\(shopName) · Sales report", "\(from.dayKey) to \(to.dayKey)",
                     "Bills: \(billCount)   Total: \(Money.format(total))", ""]
        lines += filtered.map { sale in
            "\(sale.timestamp.dayKey)  \(sale.displayNumber)\(sale.customerName)  \(sale.isCancelled ? "Cancelled" : Money.format(sale.signedTotal))"
        }
        return lines
    }

    /// Renders the report to a PDF on the device. Returns nil where PDF rendering is unavailable (Android).
    public func pdfFile() -> URL? {
        #if canImport(UIKit) && !SKIP
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(fileStem).pdf")
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        let margin: CGFloat = 36
        let lineHeight: CGFloat = 16
        let attributes: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 11)]
        let renderer = UIGraphicsPDFRenderer(bounds: page)
        do {
            try renderer.writePDF(to: url) { context in
                var y = margin
                context.beginPage()
                for line in pdfLines {
                    if y + lineHeight > page.height - margin {
                        context.beginPage()
                        y = margin
                    }
                    (line as NSString).draw(at: CGPoint(x: margin, y: y), withAttributes: attributes)
                    y += lineHeight
                }
            }
            return url
        } catch {
            return nil
        }
        #else
        return nil
        #endif
    }
}
