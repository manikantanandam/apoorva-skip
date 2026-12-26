//
//  File.swift
//  ApoorvaAppCore
//
//  Created by Manikanta Nandam on 04/10/26.
//

import Foundation
import ApoorvaServices

// In ApoorvaAppCore
@MainActor
public class ServicesContainer {
    // Lazy initialization ensures these are only created when needed
//    public lazy var offlineStorage: OfflineStorageProtocol = ApoorvaDataStore()
//    public lazy var apiClient: ApiClientProtocol = ApoorvaNetworkClient()

    /// Every Firestore service shares this one store, so reads, writes and failures are counted in one place.
    public lazy var firestoreStore: FirestoreStoring = UITestingConfig.isEnabled
        ? FirebaseFirestoreStore()
        : InstrumentedFirestoreStore(wrapping: FirebaseFirestoreStore(), analytics: analyticsService, crashReporting: crashReportingService)

    public lazy var authService: AuthServicing = UITestingConfig.isEnabled ? FakeAuthService() : AuthService()

    public lazy var userService: UserServiceProtocol = {
        #if DEBUG
        if UITestingConfig.isSeedEnabled { return FakeUserService() }
        #endif
        return UserService(authService: authService, store: firestoreStore, analytics: analyticsService, crashReporting: crashReportingService)
    }()

    public lazy var inventoryService: InventoryItemServiceProtocol = InventoryItemService(store: firestoreStore)

    public lazy var customerService: CustomerServiceProtocol = UITestingConfig.isEnabled ? NoOpCustomerService() : CustomerService(store: firestoreStore)

    public lazy var saleService: SaleServiceProtocol = UITestingConfig.isEnabled ? NoOpSaleService() : SaleService(store: firestoreStore)

    public lazy var cashflowService: CashflowTransactionServiceProtocol = CashflowTransactionService(store: firestoreStore)

    public lazy var dailyCashflowService: DailyCashflowSummaryServiceProtocol = DailyCashflowSummaryService(store: firestoreStore)

    public lazy var organizationService: OrganizationServiceProtocol = OrganizationService(store: firestoreStore)

    public lazy var heldBillService: HeldBillServiceProtocol = UITestingConfig.isEnabled ? NoOpHeldBillService() : HeldBillService(store: firestoreStore)

    public lazy var platformConfigService: PlatformConfigServicing = PlatformConfigService(store: firestoreStore)

    public lazy var organizationSetupService: OrganizationSetupServicing = OrganizationSetupService(store: firestoreStore)

    public lazy var memberInviteService: MemberInviteServicing = MemberInviteService(store: firestoreStore)

    public lazy var pinStore: PinStoring = KeychainPinStore()

    public lazy var biometrics: BiometricAuthenticating = DeviceBiometrics()

    // Firebase isn't configured under `-UITesting`; Performance throws an uncaught NSException when a trace starts, so all three are no-ops there.
    public lazy var analyticsService: AnalyticsServicing = UITestingConfig.isEnabled ? NoOpAnalyticsService() : FirebaseAnalyticsService()

    public lazy var crashReportingService: CrashReportingServicing = UITestingConfig.isEnabled ? NoOpCrashReportingService() : FirebaseCrashReportingService()

    public lazy var performanceMonitoringService: PerformanceMonitoringServicing = UITestingConfig.isEnabled ? NoOpPerformanceMonitoringService() : FirebasePerformanceMonitoringService()

    /// Shared by `AppContainer` (feeds it cursor reads/advances) and the sync engine (closes each pass).
    lazy var syncCursorTracker = SyncCursorCrashKeys(crashReporting: crashReportingService, analytics: analyticsService)

    public init() {}
}
