import SwiftUI
import ApoorvaModules
import ManiSwiftUIComponents

struct HomeTabsCoordinatorView: View {
    @Bindable var coordinator: HomeTabsCoordinator
    @Environment(\.maniTheme) var theme

    var body: some View {
        TabView(selection: $coordinator.selectedTab) {
            Group {
                if coordinator.hasOrganization {
                    HomeCoordinatorView(tabs: coordinator, coordinator: coordinator.homeCoordinator, container: coordinator.container)
                } else {
                    NoOrganizationView(onCreate: coordinator.createOrganizationTapped)
                }
            }
            .tabItem { Label("Home", systemImage: "house") }
            .tag(HomeTabsCoordinator.Tab.home)

            if coordinator.container.appSession.insightsFlags.enabled {
                Group {
                    if coordinator.hasOrganization {
                        NavigationStack {
                            Retained(coordinator.container.modulesContainer.makeInsightsViewModel(session: coordinator.container.appSession)) { viewModel in
                                InsightsView(viewModel: viewModel, tab: .overview,
                                             isServiceShop: coordinator.container.appSession.vertical.billingStyle == .services,
                                             canExport: coordinator.container.appSession.can(.exportReports)
                                                && coordinator.container.appSession.insightsFlags.export)
                            }
                            .trackScreen("insights")
                        }
                    } else {
                        NoOrganizationView(onCreate: coordinator.createOrganizationTapped)
                    }
                }
                .tabItem { Label("Insights", systemImage: ManiSymbol.name("chart.bar")) }
                .tag(HomeTabsCoordinator.Tab.insights)
            }

            if coordinator.container.appSession.customerFlags.enabled {
                Group {
                    if coordinator.hasOrganization {
                        CustomersCoordinatorView(tabs: coordinator, coordinator: coordinator.customersCoordinator, container: coordinator.container)
                    } else {
                        NoOrganizationView(onCreate: coordinator.createOrganizationTapped)
                    }
                }
                .tabItem { Label("Customers", systemImage: ManiSymbol.name("person.2")) }
                .tag(HomeTabsCoordinator.Tab.customers)
            }

            MoreCoordinatorView(tabs: coordinator, coordinator: coordinator.moreCoordinator, container: coordinator.container)
                .tabItem { Label("More", systemImage: "ellipsis") }
                .tag(HomeTabsCoordinator.Tab.more)
        }
        .tint(theme.accent.accent)
        .overlay(alignment: .bottom) {
            if coordinator.hasOrganization && coordinator.container.appSession.can(.createBill)
                && coordinator.canCreateBill && showsNewBillButton {
                newBillButton
                    .offset(y: -18)
            }
        }
        .fullScreenCover(isPresented: $coordinator.isPresentingNewBill) {
            NewBillCoordinatorView(coordinator: coordinator.newBillCoordinator, container: coordinator.container)
        }
        .fullScreenCover(item: $coordinator.createOrganizationCoordinator) { onboarding in
            NavigationStack {
                OnboardingCoordinatorView(coordinator: onboarding)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { coordinator.createOrganizationCoordinator = nil }
                        }
                    }
            }
        }
    }

    /// On Android the window shrinks when the keyboard opens and the overlay rides up with it, covering forms'
    /// Save buttons (`ignoresSafeArea(.keyboard)` doesn't help there), so the button shows only on tab roots.
    private var showsNewBillButton: Bool {
        #if os(Android)
        coordinator.isAtTabRoot
        #else
        true
        #endif
    }

    /// Raised 52pt "New bill" button: a circle in Clean, an accent square in Bold (docs/04).
    private var newBillButton: some View {
        Button(action: coordinator.newBillTapped) {
            Image(systemName: "plus")
                .font(.title2.weight(.semibold))
                .foregroundStyle(theme.accent.on)
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: theme.style == .bold ? 14 : 26, style: .continuous)
                        .fill(theme.accent.accent)
                )
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
        }
        .accessibilityLabel("New bill")
    }
}
