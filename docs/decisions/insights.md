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

## Cashflow analytics (standalone)
- More > Money > Cashflow analytics (`MoneyRoute.cashflowAnalytics`), shown with the Cashflow row under `cashflow.enabled`. `CashflowAnalyticsView`/`CashflowAnalyticsViewModel` in `Money/`, loaded from `CashflowTransactionRepositoryProtocol.getCashflowTransactions()` and filtered in memory.
- Ranges: 30 days (daily), 3 months (weekly), 6/12 months (monthly), each compared with the equal-length range before it. Deleted entries and internal transfers are excluded.
- Shows cash in/out/net KPIs with % change, cumulative net line, in and out lines, cash vs UPI split, and category and sub-category breakdowns for both directions.
- Momentum (accelerating / slowing / steady) = average of the recent half of buckets vs the earlier half, ±10% threshold. Applied to in, out, net and every category row. Note rising cash out reads as "accelerating", not good or bad.
- Not yet built or run; no tests yet.

## Monthly & yearly progress reports
- More > Reports > "Monthly & yearly" (new Reports group after People; route still `SalesRoute.progressReports`), since it mixes sales and cashflow. Gated like Sales analytics (`insights.view` + `viewInsights`). `ProgressReportsView`/`ProgressReportsViewModel` in `Money/`.
- Monthly starts at the last 12 months, yearly at the last 5 years; a "Show earlier" button pushes a new screen (`SalesRoute.progressReports(page:granularity:)`) with the previous 12 months / 5 years, titled with its range, while older data exists. Only page 0 has the Monthly/Yearly toggle; earlier pages keep the granularity they were opened with. Chosen over growing one list so each screen stays one page. Each row: sales, bill count, average bill, % sales change vs the period before, plus cash in/out/net. Bar charts for sales and net cashflow above the tables.
- Sales are a separate section from cashflow (cashflow already contains sale takings), so sales are never added to cash totals. Cashflow section hidden when `cashflow.enabled` is off.
- Loads all sales and cashflow entries and buckets in memory (no SQL aggregates yet). Not yet built or run; no tests yet.

## Inventory reports
- More > Reports > "Inventory reports" (route `SalesRoute.inventoryReports`), same gating as Monthly & yearly. `InventoryReportsView`/`InventoryReportsViewModel` in `Money/`.
- Item-wise tab: per item qty sold, revenue, profit (needs cost price; weight-sold lines have none) and stock left for an `InventoryReportPeriod` (Today, Week, Month, Last month, 3 months, This year, All time; a menu picker, own enum so `InsightsPeriod` is untouched), sortable by revenue/quantity/profit. Returns subtract; custom and package lines are skipped.
- No Stock tab: the stock snapshot (value, low, out of stock) already has its own entry in More, so this screen only adds dead stock (in stock, nothing sold in the period) below the item list.
- Loads all sales and items and filters in memory. Not yet built or run; no tests yet.
