//
//  RepositoryContainer.swift
//  ApoorvaAppCore
//
//  Created by Manikanta Nandam on 10/10/26.
//

import Foundation
import ApoorvaServices
import ApoorvaRepository
import ApoorvaModels
import ApoorvaOfflineStorage

// In ApoorvaAppCore
@MainActor
public class RepositoryContainer {
    private let servicesContainer: ServicesContainer
    private let offlineStorageContainer: OfflineStorageContainer

    public init(servicesContainer: ServicesContainer,
                offlineStorageContainer: OfflineStorageContainer) {
        self.servicesContainer = servicesContainer
        self.offlineStorageContainer = offlineStorageContainer
    }

    public lazy var userRepository = UserRepository(
        userDefaults: offlineStorageContainer.userDefaultsStorage,
        authService: servicesContainer.authService,
        userService: servicesContainer.userService
    )

    public lazy var inventoryRepository: InventoryItemRepositoryProtocol = InventoryItemRepository(
        storage: offlineStorageContainer.inventoryItemsLocalStorage,
        service: servicesContainer.inventoryService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    public lazy var customerRepository: CustomerRepositoryProtocol = CustomerRepository(
        storage: offlineStorageContainer.customersLocalStorage,
        service: servicesContainer.customerService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    public lazy var heldBillRepository: HeldBillRepositoryProtocol = HeldBillRepository(
        storage: offlineStorageContainer.heldBillsLocalStorage,
        service: servicesContainer.heldBillService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    public lazy var saleRepository: SaleRepositoryProtocol = SaleRepository(
        storage: offlineStorageContainer.salesLocalStorage,
        service: servicesContainer.saleService,
        customerService: servicesContainer.customerService,
        heldBillRepository: heldBillRepository,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage,
        performanceMonitoringService: servicesContainer.performanceMonitoringService
    )

    public lazy var cashflowRepository: CashflowTransactionRepositoryProtocol = CashflowTransactionRepository(
        storage: offlineStorageContainer.cashflowLocalStorage,
        service: servicesContainer.cashflowService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    public lazy var dailyCashflowRepository: DailyCashflowSummaryRepositoryProtocol = DailyCashflowSummaryRepository(
        storage: offlineStorageContainer.dailyCashflowStorage,
        service: servicesContainer.dailyCashflowService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    public lazy var organizationRepository: OrganizationRepositoryProtocol = OrganizationRepository(
        storage: offlineStorageContainer.organizationStorage,
        service: servicesContainer.organizationService,
        userRepository: userRepository,
        syncStorage: offlineStorageContainer.syncStorage
    )

    // MARK: - Org collections (local-first, synced under organizations/{orgId}/...)

    public lazy var orgContext: OrgContextProviding = UserRepositoryOrgContext(userRepository: userRepository)

    /// Builds a repository for any `OrgDocument` collection, sharing the local DB and sync cursors.
    public func makeOrgCollectionRepository<Document: OrgDocument>(_ type: Document.Type) -> OrgCollectionRepository<Document> {
        OrgCollectionRepository<Document>(
            storage: OrgCollectionLocalStorage(database: offlineStorageContainer.skipSqlDatabase),
            service: OrgCollectionService(store: servicesContainer.firestoreStore),
            context: orgContext,
            syncStorage: offlineStorageContainer.syncStorage
        )
    }

    public lazy var auditRepository = makeOrgCollectionRepository(AuditEvent.self)
    public lazy var customerLedgerRepository = makeOrgCollectionRepository(CustomerLedgerEntry.self)
    public lazy var stockMovementRepository = makeOrgCollectionRepository(StockMovement.self)
    public lazy var auditLogger: AuditLogging = AuditLogger(repository: auditRepository, context: orgContext)
    public lazy var settingsRepository = makeOrgCollectionRepository(OrgSettings.self)
    public lazy var storeRepository = makeOrgCollectionRepository(Store.self)
    /// Members come from the legacy `users` collection; there is no `members` collection.
    public lazy var memberRepository = UsersMemberRepository(userRepository: userRepository, context: orgContext)
    public lazy var supplierRepository = makeOrgCollectionRepository(Supplier.self)
    public lazy var servicePackageRepository = makeOrgCollectionRepository(ServicePackage.self)
    public lazy var customerPackageRepository = makeOrgCollectionRepository(CustomerPackage.self)
    public lazy var orderRepository = makeOrgCollectionRepository(Order.self)
    public lazy var warrantyClaimRepository = makeOrgCollectionRepository(WarrantyClaim.self)
    public lazy var categoryRepository = makeOrgCollectionRepository(ItemCategory.self)
    public lazy var purchaseRepository = makeOrgCollectionRepository(Purchase.self)
    public lazy var supplierLedgerRepository = makeOrgCollectionRepository(SupplierLedgerEntry.self)
    public lazy var expenseRepository = makeOrgCollectionRepository(Expense.self)
    public lazy var dayCloseRepository = makeOrgCollectionRepository(DayClose.self)
    public lazy var attendanceRepository = makeOrgCollectionRepository(AttendanceRecord.self)
    public lazy var salaryPaymentRepository = makeOrgCollectionRepository(SalaryPayment.self)
    public lazy var stockCountSessionRepository = makeOrgCollectionRepository(StockCountSession.self)

    public lazy var cashBook = CashBook(repository: cashflowRepository)

    public lazy var stockRepository: StockRepositoryProtocol = StockRepository(
        inventoryRepository: inventoryRepository, movements: stockMovementRepository, purchases: purchaseRepository,
        supplierLedger: supplierLedgerRepository, sessions: stockCountSessionRepository, cashBook: cashBook, audit: auditLogger)

    public lazy var moneyRepository: MoneyRepositoryProtocol = MoneyRepository(
        expenses: expenseRepository, dayCloses: dayCloseRepository, summaries: dailyCashflowRepository,
        cashBook: cashBook, audit: auditLogger)

    public lazy var peopleRepository: PeopleRepositoryProtocol = PeopleRepository(
        attendance: attendanceRepository, salaryPayments: salaryPaymentRepository, expenses: expenseRepository,
        cashBook: cashBook, audit: auditLogger)

    /// Collecting dues: ledger, customer balance, cash book, audit.
    public lazy var duesRepository: DuesRepositoryProtocol = DuesRepository(
        customerRepository: customerRepository,
        ledgerRepository: customerLedgerRepository,
        cashflowRepository: cashflowRepository,
        audit: auditLogger
    )

    /// Keeps a bill's stock, dues and audit trail consistent across save / cancel / edit.
    public lazy var saleLifecycleRepository: SaleLifecycleRepositoryProtocol = SaleLifecycleRepository(
        saleRepository: saleRepository,
        inventoryRepository: inventoryRepository,
        customerRepository: customerRepository,
        stockMovements: stockMovementRepository,
        ledger: customerLedgerRepository,
        audit: auditLogger
    )

    /// Pulls every collection down. Call on sign-in, on foreground, and on pull-to-refresh.
    public lazy var syncEngine: SyncEngine = {
        let inventory = inventoryRepository
        let customers = customerRepository
        let sales = saleRepository
        let heldBills = heldBillRepository
        let cashflow = cashflowRepository
        let dailyCashflow = dailyCashflowRepository
        return SyncEngine(repositories: [
            SyncAdapter("inventory", pendingWrites: { await inventory.pendingWriteCount() }) { try await inventory.sync(force: $0) },
            SyncAdapter("customers", pendingWrites: { await customers.pendingWriteCount() }) { try await customers.sync(force: $0) },
            SyncAdapter("sales", pendingWrites: { await sales.pendingWriteCount() }) { try await sales.sync(force: $0) },
            SyncAdapter("heldBills", pendingWrites: { await heldBills.pendingWriteCount() }) { try await heldBills.sync(force: $0) },
            SyncAdapter("cashflow", pendingWrites: { await cashflow.pendingWriteCount() }) { try await cashflow.sync(force: $0) },
            SyncAdapter("dailyCashflowSummaries", pendingWrites: { await dailyCashflow.pendingWriteCount() }) { try await dailyCashflow.sync(force: $0) },
            settingsRepository,
            storeRepository,
            supplierRepository,
            servicePackageRepository,
            customerPackageRepository,
            orderRepository,
            warrantyClaimRepository,
            categoryRepository,
            purchaseRepository,
            supplierLedgerRepository,
            expenseRepository,
            dayCloseRepository,
            attendanceRepository,
            salaryPaymentRepository,
            customerLedgerRepository,
            stockMovementRepository,
            stockCountSessionRepository,
            auditRepository
        ], performanceMonitoringService: servicesContainer.performanceMonitoringService,
           crashReportingService: servicesContainer.crashReportingService,
           analyticsService: servicesContainer.analyticsService,
           usageFlusher: servicesContainer.firestoreStore as? UsageFlushing,
           passObserver: { [tracker = servicesContainer.syncCursorTracker] in tracker.endPass() })
    }()

    /// Clears all local SQLite tables and the cached-user UserDefaults keys, in place, no restart needed.
    public func clearLocalData() async throws {
        try await offlineStorageContainer.skipSqlDatabase.clearAllLocalData()
        offlineStorageContainer.userDefaultsStorage.removeAll(matchingPrefix: "user_")
    }
}
