import Foundation
import SkipFuse
import Observation
import ApoorvaModels

@MainActor
@Observable
final class HomeTabsCoordinator {
    enum Tab: Hashable {
        /// `more` is the Store tab (name kept for the many `showMore` call sites).
        case home, insights, more, settings
    }

    let container: AppContainer
    /// App-level coordinator, for global sheets (search, sync, locked feature…).
    weak var appCoordinator: AppCoordinator?
    var selectedTab: Tab = .home
    var isPresentingNewBill = false
    /// Org setup opened from the no-organization empty state; dismissed when the new org rebuilds these tabs.
    var createOrganizationCoordinator: OnboardingCoordinator?

    let homeCoordinator = HomeCoordinator()
    let moreCoordinator = MoreCoordinator()
    let settingsCoordinator = MoreCoordinator()
    let newBillCoordinator = NewBillCoordinator()

    init(container: AppContainer, appCoordinator: AppCoordinator? = nil) {
        self.container = container
        self.appCoordinator = appCoordinator
    }

    /// True while the selected tab shows its first screen (nothing pushed).
    var isAtTabRoot: Bool {
        switch selectedTab {
        case .home: homeCoordinator.path.isEmpty
        case .insights: true
        case .more: moreCoordinator.path.isEmpty
        case .settings: settingsCoordinator.path.isEmpty
        }
    }

    var hasOrganization: Bool { container.appSession.orgId != nil }

    func createOrganizationTapped() {
        let onboarding = OnboardingCoordinator(container: container, root: .chooseVertical, appCoordinator: appCoordinator)
        onboarding.onDismiss = { [weak self] in self?.createOrganizationCoordinator = nil }
        createOrganizationCoordinator = onboarding
    }

    var canCreateBill: Bool { container.appSession.billingFlags.create }

    func newBillTapped() {
        guard canCreateBill else { return }
        isPresentingNewBill = true
    }

    /// Opens New Bill with a cart already filled in: a customer attached, an order's balance, a held bill.
    func startBill(with cart: PosCart, heldBillId: String? = nil) {
        guard canCreateBill else { return }
        newBillCoordinator.pendingCart = cart
        newBillCoordinator.pendingHeldBillId = heldBillId
        newBillCoordinator.popToRoot()
        isPresentingNewBill = true
    }

    func select(_ tab: Tab) {
        selectedTab = tab
    }

    func present(_ route: GlobalRoute) {
        appCoordinator?.present(route)
    }

    /// Shows the "ask your owner" / upgrade screen for something the member can't use.
    func showLocked(_ reason: String) {
        appCoordinator?.present(.lockedFeature(reason: reason))
    }

    // MARK: - Cross-tab navigation

    /// Opens `route` on the Store tab, or on the Settings tab for settings / admin / console / developer routes.
    func showMore(_ route: MoreRoute) {
        let isSettingsRoute: Bool
        switch route {
        case .settings, .admin, .console, .developer: isSettingsRoute = true
        default: isSettingsRoute = false
        }
        let target = isSettingsRoute ? settingsCoordinator : moreCoordinator
        selectedTab = isSettingsRoute ? .settings : .more
        target.popToRoot()
        target.push(route)
    }

    func showCustomers(_ route: CustomersRoute? = nil) {
        showMore(.customers(.list))
        if let route, route != .list { moreCoordinator.push(.customers(route)) }
    }

    func showBill(_ saleId: String) {
        showMore(.sales(.bills))
        moreCoordinator.push(.sales(.billDetail(billId: saleId)))
    }

    func showBills() {
        showMore(.sales(.bills))
    }
}
