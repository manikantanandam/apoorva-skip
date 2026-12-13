# Coordinator pattern: keep route-state design over MVVM-C factory style

**Date:** 2026-11-10
**Context:** Discussion of whether to keep the existing SwiftUI Coordinator pattern in `ApoorvaAppCore/Router/Coordinators/*` or move to a classic MVVM-C variant where the Coordinator builds the View+ViewModel pair and returns the View.

## Exploration
- Each feature Coordinator (`AppCoordinator.swift`, `HomeCoordinator.swift`, `HomeTabsCoordinator.swift`, etc.) is an `@Observable @MainActor` class holding only route state — `path: [Route]`, `presentedSheet: Route?` — never a reference to a View or ViewModel instance.
- Views own their own ViewModel via the DI container (e.g. `HomeCoordinatorView.swift` builds `HomeViewModel` through `container.makeHomeViewModel(...)`), and only read/mutate the injected Coordinator for navigation state.
- No ViewModel holds a reference back to any Coordinator; navigation is triggered via callbacks passed from the View into its action handlers.
- One weak parent→child back-reference exists (`HomeTabsCoordinator.swift`: `weak var appCoordinator`), scoped to parent-child only.

## Decision
- Keep the current route-state-only Coordinator design. Do not introduce a Coordinator-as-factory pattern (Coordinator constructs and returns the View+ViewModel pair).

## Why
- The route-state design fits SwiftUI's declarative/value-type model better than a factory-style Coordinator that owns and returns Views.
- It avoids the classic VM→Coordinator back-reference problem entirely.
- It avoids the Coordinator becoming a god-object that owns the whole screen's object graph, which a factory-style Coordinator tends toward.

## Tabs: Home · Insights · Store · Settings
- The "More" tab was split. Tabs are now Home, Insights (still gated by `insightsFlags.enabled`), Store (business groups, incl. Reports) and Settings (Invitations, Account, Appearance, Admin, Console, Help, Developer).
- Both new tabs reuse `MoreCoordinatorView`/`MoreRoute` with a `MoreMenuMode` (`.store`/`.settings`); each has its own `MoreCoordinator` (`moreCoordinator` = Store, `settingsCoordinator`). `Tab.more` is the Store tab (name kept to limit churn).
- `HomeTabsCoordinator.showMore` sends `.settings/.admin/.console/.developer` routes to the Settings tab, everything else to Store. Screen analytics names are now `store`/`settings` (was `more`).
- The "New bill" FAB moved from the centre of the tab bar (it covered the Store tab with 3 tabs) to a "+ New bill" pill at bottom-trailing, 64pt above the bottom edge (`HomeTabsCoordinatorView`). It shows on the Home tab only (not Insights/Store/Settings); other tabs start bills via their own entry points (customer detail, orders, held bills). Accessibility label "New bill" is unchanged, so UI tests still find it. The 64pt offset is eyeballed from a screenshot of the iOS 26 floating tab bar; adjust if it sits too high/low on other OS versions.
- iOS `HomeScreen.openCustomers` taps the "Store" tab. Not built/tested yet; unit tests that assume `.more` for non-settings routes still hold.
