//
//  ReportsViewModel.swift
//  ApoorvaAdminCore
//

import Foundation
import Observation

@MainActor
@Observable
public final class ReportsViewModel {
    public var period: AdminReportPeriod = .last30Days
    public private(set) var report: AdminPlatformReport?
    public private(set) var isLoading = false
    public private(set) var errorMessage: String?

    @ObservationIgnored private let service: AdminReportsService

    public init(service: AdminReportsService) {
        self.service = service
    }

    /// Runs the aggregations for the selected period. A newer call wins if the period changes mid-load.
    public func load() async {
        let requested = period
        isLoading = true
        defer { isLoading = false }
        do {
            let result = try await service.platformReport(period: requested)
            guard requested == period else { return }
            report = result
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    public var csv: String? {
        report.map(AdminReportCSV.organizations)
    }
}
