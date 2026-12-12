# Insights

## Decision
- Per-feature insights are new tabs on the existing Insights screen, not separate screens per feature: Stock, Cashflow, Suppliers, People (next to Overview, Profit, Items, Customers, Staff, Reports).
- Customers & dues already had a tab (dues ageing, top customers); no change.
- `InsightsViewModel` stays the single source; new repositories (suppliers, purchases, supplier ledger, attendance, salary, day close) are optional init params wired in `ModulesContainer.makeInsightsViewModel`.
- Metrics live in `Money/InsightsFeatureMetrics.swift`, views in `Money/InsightsFeatureScreens.swift`.

## Why
- User chose tabs over a toolbar button in each feature; one view model and one period selector keeps the numbers consistent.
- Not yet built or tested; no route/flag gating per tab yet (all tabs show for anyone with `insights.view`).

## Sales Reports and Sales Analytics (standalone)
- Two dedicated screens in More > Money next to Insights: `SalesAnalyticsView` (trend, payment mix, top items/categories, staff) and `SalesReportsView` (custom date range, status/mode/staff/search filters, totals, CSV + PDF export).
- Each has its own view model (`SalesAnalyticsViewModel`, `SalesReportsViewModel`) and loads through `SaleRepositoryProtocol.getSales(from:to:)`. The default implementation filters `getSales()` in memory, since there are no SQL aggregates yet.
- Reuses `ShopMetrics` and `InsightsPeriod` from Insights. Gated by `insights.view` + `viewInsights`; export by `exportReports` + `insights.export`.
- PDF is rendered on device with `UIGraphicsPDFRenderer` (iOS only; returns nil on Android).
- Not yet built or run.

## Navigation move: Insights tab + More > Sales
- The Bills tab is replaced by an Insights tab (`HomeTabsCoordinator.Tab.insights`, overview view, own `NavigationStack`). Insights no longer appears in More > Money.
- New More > Sales group: Bills, Sales analytics, Sales reports (routes in `SalesRoute`, `MoreRoute.sales`). Bills list/detail/cancel/edit/receipt and the filters sheet now live in `MoreCoordinatorView`; `BillsCoordinator`, `BillsRoute` and `BillsCoordinatorView` were deleted.
- `showBill`/`showBills` (Home, Customers) now jump to More > Sales > Bills. Bills is always shown; Sales analytics/reports stay gated by `insights.view` + `viewInsights`.
- Not yet built or run.

## `insights.enabled` master flag
- `InsightsConfig.enabled` (default `true`) hides the Insights tab (`HomeTabsCoordinatorView`), Sales analytics/reports and Staff in More (`MoreMenuView`). `view`/`export` still apply on top.
- Console: `insights` JSON parameter in `apoorva-debug-8f9eb` now includes `"enabled": true` (full template redeployed). Production projects untouched; compiled default applies there.
- Not yet built or run.
