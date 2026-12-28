//
//  MainView.swift
//  ApoorvaAppCore
//
//  Created by Manikanta Nandam on 04/10/26.
//

import SwiftUI
import ApoorvaModules
import ApoorvaServices
import ManiSwiftUIComponents

/// The one `AppCoordinator` per process. `@State`'s initial value is evaluated every time `MainView` is
/// re-created (often on Android), and each extra coordinator opened its own database connection and started
/// its own sync, which caused "database is locked" errors.
@MainActor
enum RootCoordinator {
    static let instance = AppCoordinator()
}

public struct MainView: View {

    @State var coordinator = RootCoordinator.instance
    @Environment(\.scenePhase) var scenePhase

    public init() {}

    public var body: some View {
        Group {
            switch coordinator.sessionState {
            case .loading:
                LaunchView()
            case .onboarding(let onboardingCoordinator):
                OnboardingCoordinatorView(coordinator: onboardingCoordinator)
            case .home(let homeTabsCoordinator):
                HomeTabsCoordinatorView(coordinator: homeTabsCoordinator)
            case .selectOrganization(let viewModel):
                SelectOrganizationView(viewModel: viewModel)
            }
        }
        .environment(coordinator)
        .onOpenURL { url in
            // Google sign-in returns to the app through its reversed-client-ID URL scheme.
            _ = AuthService.handleOpenURL(url)
        }
        .environment(coordinator.appContainer.appSession)
        .overlay(alignment: .topTrailing) {
            EnvironmentBadgeView(environment: coordinator.appContainer.environment)
                .padding(.trailing, 8)
                .allowsHitTesting(false)
        }
        .sheet(item: $coordinator.presentedGlobalRoute) { route in
            GlobalRouteView(route: route, coordinator: coordinator)
                .maniTheme(from: coordinator.appContainer.themeStore)
                .trackScreen(route, in: "global")
        }
        .fullScreenCover(item: $coordinator.fullScreenBlockingRoute) { route in
            GlobalRouteView(route: route, coordinator: coordinator)
                .maniTheme(from: coordinator.appContainer.themeStore)
                .trackScreen(route, in: "global")
        }
        .maniTheme(from: coordinator.appContainer.themeStore)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, case .ready = coordinator.phase {
                Task { await coordinator.syncAll() }
                coordinator.resumePeriodicSync()
            } else {
                coordinator.pausePeriodicSync()
            }
        }
        .environment(\.analyticsService, coordinator.appContainer.servicesContainer.analyticsService)
    }
}

/// Shown while the session resolves: the brand mark (same look as the splash screen).
struct LaunchView: View {
    @Environment(\.maniTheme) var theme

    var body: some View {
        VStack(spacing: ManiSpacing.sm) {
            Text("Apoorva")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(theme.accent.accent)
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.base.background.ignoresSafeArea())
    }
}

#if !os(Android)
#Preview {
    MainView()
}
#endif
