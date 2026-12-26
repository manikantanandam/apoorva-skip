//
//  File.swift
//  ApoorvaRepository
//
//  Created by Manikanta Nandam on 12/10/26.
//

import Foundation
import ApoorvaOfflineStorage
import ApoorvaModels
import ApoorvaServices
import ManiLogger

private let logger = AppLogger(category: .sync)

public protocol SaleRepositoryProtocol: Sendable {
    func getSales() async throws -> [Sale]
    func getSale(id: String) async throws -> Sale?
    func saveSale(sale: Sale) async throws
    func updateSale(_ sale: Sale) async throws
    func deleteSale(id: String) async throws // Hard delete
    func markAsDeleted(id: String) async throws  // Soft delete
    func confirmSale(_ sale: Sale, heldBillId: String?) async throws
    /// Marks a sale cancelled with a reason (soft status change, never deleted). Returns the updated sale.
    @discardableResult
    func cancelSale(id: String, reason: String, by staffId: String) async throws -> Sale?
    /// Saves an edited sale (lines, totals, payments) along with why it was edited.
    func editSale(_ sale: Sale, reason: String) async throws
    func sync(force: Bool) async throws
    func pendingWriteCount() async -> Int
    /// Sales whose timestamp falls in `from...to`.
    func getSales(from: Date, to: Date) async throws -> [Sale]
}

public extension SaleRepositoryProtocol {
    func pendingWriteCount() async -> Int { 0 }

    func getSales(from: Date, to: Date) async throws -> [Sale] {
        try await getSales().filter { $0.timestamp >= from && $0.timestamp <= to }
    }
}

public final actor SaleRepository: SaleRepositoryProtocol {

    let storage: SaleStorageProtocol
    let service: SaleServiceProtocol
    let customerService: CustomerServiceProtocol
    let heldBillRepository: HeldBillRepositoryProtocol
    let userRepository: UserRepositoryProtocol
    let syncStorage: SyncStorage
    let performanceMonitoringService: PerformanceMonitoringServicing

    public init(storage: SaleStorageProtocol,
                service: SaleServiceProtocol,
                customerService: CustomerServiceProtocol,
                heldBillRepository: HeldBillRepositoryProtocol,
                userRepository: UserRepositoryProtocol,
                syncStorage: SyncStorage,
                performanceMonitoringService: PerformanceMonitoringServicing = NoOpPerformanceMonitoringService()) {
        self.storage = storage
        self.service = service
        self.customerService = customerService
        self.heldBillRepository = heldBillRepository
        self.userRepository = userRepository
        self.syncStorage = syncStorage
        self.performanceMonitoringService = performanceMonitoringService
    }

    public func getSales() async throws -> [Sale] {
        try await storage.getSales()
    }

    public func getSale(id: String) async throws -> Sale? {
        try await storage.getSale(id: id)
    }

    /// Writes the confirmed sale (local cache + Firestore), bumps the customer's running
    /// stats, and clears the held bill it was resumed from, if any. Not atomic — there's no
    /// Firestore batch primitive on `FirestoreStoring` yet — but each step is independently
    /// idempotent-safe to retry.
    public func confirmSale(_ sale: Sale, heldBillId: String?) async throws {
        try await storage.saveSale(sale: sale)

        let user = try await userRepository.getCurrentUser()
        guard let orgId = user.selectedOrganization?.orgId else { return }

        try await performanceMonitoringService.measure("sync_push") {
            try await service.addSale(sale, for: orgId)
        }
        try await customerService.upsertCustomerAfterSale(
            phone: sale.customerPhone,
            name: sale.customerName,
            saleAmount: sale.netPayable,
            saleDate: sale.timestamp,
            for: orgId
        )

        if let heldBillId {
            try await heldBillRepository.deleteHeldBill(id: heldBillId)
        }
    }

    public func saveSale(sale: Sale) async throws {
        try await storage.saveSale(sale: sale)
    }

    public func updateSale(_ sale: Sale) async throws {
        try await storage.updateSale(sale: sale)
    }

    public func deleteSale(id: String) async throws {
        try await storage.deleteSale(id: id)
    }

    public func markAsDeleted(id: String) async throws {
        try await storage.markAsDeleted(id: id)
    }

    @discardableResult
    public func cancelSale(id: String, reason: String, by staffId: String) async throws -> Sale? {
        guard var sale = try await storage.getSale(id: id), !sale.isCancelled else { return nil }
        let now = Date()
        sale.status = "Cancelled"
        sale.cancelReason = reason
        sale.cancelledBy = staffId
        sale.cancelledAt = now
        sale.updatedAt = now
        try await storage.updateSale(sale: sale)

        let user = try await userRepository.getCurrentUser()
        if let orgId = user.selectedOrganization?.orgId {
            try await service.updateSaleStatus(saleId: id, status: sale.status, reason: reason, by: staffId, at: now, for: orgId)
        }
        return sale
    }

    public func editSale(_ sale: Sale, reason: String) async throws {
        var edited = sale
        let now = Date()
        edited.editReason = reason
        edited.editedAt = now
        edited.updatedAt = now
        try await storage.updateSale(sale: edited)

        let user = try await userRepository.getCurrentUser()
        if let orgId = user.selectedOrganization?.orgId {
            try await service.updateSale(edited, for: orgId)
        }
    }

    public func sync(force: Bool) async throws {
        let user = try await userRepository.getCurrentUser()
        guard let orgId = user.selectedOrganization?.orgId else {
            logger.info("sales.sync: skipped, no selected organization")
            return
        }

        let sales: [Sale]

        let lastUpdatedDate = try? await syncStorage.getLastSyncTimestamp(for: Sale.table.name)
        if let lastUpdatedDate, !force {
            let queryStart = SyncCursor.queryStart(from: lastUpdatedDate)
            logger.info("sales.sync: org=\(orgId) mode=delta force=\(force) storedCursor=\(SyncCursor.describe(lastUpdatedDate)) queryStart=\(SyncCursor.describe(queryStart.timeIntervalSince1970))")
            sales = try await service.getSales(since: queryStart, for: orgId)
        } else {
            logger.info("sales.sync: org=\(orgId) mode=full force=\(force) storedCursor=\(SyncCursor.describe(lastUpdatedDate)) queryStart=none")
            sales = try await service.getSales(for: orgId)
        }
        // New sales match on `timestamp`, edits/cancellations on `updatedAt` — track whichever is newest.
        let latest = SyncCursor.latest(sales.flatMap { [$0.timestamp, $0.updatedAt] })
        logger.info("sales.sync: fetched \(sales.count) sales from Firestore newestFetched=\(SyncCursor.describe(latest?.timeIntervalSince1970))")
        try await storage.saveSales(sales: sales)

        guard let latest else { return }
        try await syncStorage.updateSyncTimestamp(for: Sale.table.name, timestamp: latest.timeIntervalSince1970)
        logger.info("sales.sync: cursor advanced to \(SyncCursor.describe(latest.timeIntervalSince1970))")
    }

    public func pendingWriteCount() async -> Int {
        guard let orgId = try? await userRepository.getCurrentUser().selectedOrganization?.orgId else { return 0 }
        return (try? await service.pendingWriteCount(for: orgId)) ?? 0
    }
}
