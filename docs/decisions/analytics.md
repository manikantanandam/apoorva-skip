# App analytics (Firebase / GA4): what we log and why

**Date:** 2026-11-25
**Context:** We want Google Analytics to cover the whole billing app. Before this change it logged only `sign_in_method`, `bill_saved` and `trial_started`, plus the user properties set in `AppSession`.

## Exploration
- `AnalyticsServicing` (`ApoorvaServices/Observability`) already wraps Firebase. The event catalogue lives in `AnalyticsServicing.swift`, as static `AnalyticsEvent` factories.
- View models take `analyticsService: AnalyticsServicing = NoOpAnalyticsService()` as their last init parameter, and `ModulesContainer` injects the real service. Every feature screen builds its view model through a `ModulesContainer` factory, so wiring a factory covers the whole app.
- Navigation is route-state coordinators (`docs/decisions/coordinator-pattern.md`). Each coordinator view renders its routes through `destination(for:)`, which gives one place per area to name screens.
- `AnalyticsParameterValue` is flat: string, int, double, bool. GA4's `items` array isn't supported, and keeping it flat avoids depending on how Skip's Android bridge converts nested bundles.

## Decision
- **Screen views:** `View.trackScreen(_:in:)` (`ApoorvaAppCore/Router/Views/ScreenTracking.swift`) logs `screen_view` on `onAppear`. The name is `<area>_<route case>`; associated values (ids, phone numbers) are dropped. The service is passed down through an environment value set in `MainView`. Automatic screen reporting is turned off on iOS (`FirebaseAutomaticScreenReportingEnabled`) and Android (`google_analytics_automatic_screen_reporting_enabled`), because SwiftUI and the single Android activity would only report wrapper names.
- **Ecommerce:** uses the GA4 recommended event names `add_to_cart`, `remove_from_cart`, `begin_checkout`, `purchase` and `refund`, so the built-in Monetisation reports fill in without custom setup. `purchase.transaction_id` is the sale id. A return bill logs `refund` against the original sale, and a cancelled bill logs a full `refund` with no value. `bill_saved` stays for continuity with existing dashboards.
- **Amounts:** exact `value` + `currency: "INR"`, as the user chose on 2026-11-25. This replaces the earlier "no per-customer amounts" rule in docs/06. Names, phone numbers and free-text notes are still never sent; a cancel logs only the preset reason.
- **Reliability:** `SyncEngine` logs one `sync_completed` per `syncAll` pass (duration, collection count, failed count), never one per collection. It also logs `sync_failed` with the collection key and the error *type* name; the error message can contain data, so it isn't sent.

## Follow-up: missing events added (2026-12-03)
- **Funnel:** `onboarding_step` (vertical chosen = 1, shop created = 2) in `ShopSetupViewModel`; `first_bill_saved` in `CheckoutViewModel`, guarded by a `UserDefaults` flag (`analytics.firstBillChecked`) so only the first save loads all sales.
- **Plan limits:** `limit_80pct`, `limit_reached`, `limit_grace_exhausted` come from `AppSession.refreshPlanStatus`, once per launch each.
- **Operations:** `staff_switched` (`AppSession.actAs`), `day_closed`, `stock_count_finished`, `stock_adjusted`, `warranty_claimed`, `attendance_marked`, `salary_paid`. Each VM takes `analyticsService` with a no-op default, injected in `ModulesContainer`.
- **Console:** register `step`, `scope`, `action`, `status`, `difference` as custom dimensions/metrics.

## Follow-up: Firestore usage and failures (2026-12-03)
- **Exploration:** every Firestore call already goes through the `FirestoreStoring` seam, but nothing counted calls or documents read. Only sync pass results (`sync_completed`/`sync_failed`) were logged, so per-collection read cost was invisible.
- **Decision:** `InstrumentedFirestoreStore` (`ApoorvaServices/Firestore`) wraps `FirebaseFirestoreStore`. `ServicesContainer.firestoreStore` is the one shared instance, injected into every Firestore service and into `OrgCollectionService`; UI-testing runs use the plain store.
- **Events:** `firestore_usage` is one event per operation+collection bucket (`calls`, `docs_read`, `errors`, `avg_ms`, `max_ms`), flushed at the end of each sync pass (`SyncEngine` takes a `UsageFlushing`) or after 100 calls / 5 minutes. `firestore_error` fires per failed call with the error type only. Each call also writes a `logger.debug`/`error` line in the `network` category.
- **Privacy:** only collection names are sent (`organizations/customers`), never org or document ids.
- **Read counting:** a query counts the documents it returned (minimum 1), a document get counts 1, each listener snapshot counts 1. Cache-only `pendingWriteCount` is not counted. The seam can't tell cache from server reads, so `docs_read` is an upper bound on billed reads.
- **Not covered:** writes queued offline can't report their own failure (`setData` is fire-and-forget; only the Android task path logs), and Auth and Remote Config network calls aren't instrumented.
- **Console:** register `operation`, `collection`, `calls`, `docs_read`, `errors` as custom dimensions/metrics, then chart `docs_read` by `collection` in BigQuery.

## Follow-up: iOS dSYM upload for fatal crashes (2026-12-13)
- **Exploration:** Crashlytics captures fatal crashes automatically on both platforms, and Android already applies the Gradle plugin. iOS had no dSYM upload, so fatals would arrive unsymbolicated.
- **Decision:** `app/Darwin/Apoorva.xcodeproj` has an "Upload Crashlytics dSYMs" run-script phase (last in the "Apoorva App" target) that calls the `firebase-ios-sdk` `Crashlytics/run` script. It runs for Release builds only and warns instead of failing if the script isn't found.
- **Not covered:** Crashlytics doesn't track hangs; see the hang and ANR follow-up below.

## Follow-up: hang and ANR detection (2026-12-13)
- **Exploration:** Crashlytics reports crashes only. On Android 11+ it also reports ANRs (from `ApplicationExitInfo`), so Android needs nothing new. iOS has no equivalent: a frozen UI that the user force-quits leaves no record.
- **Decision:** `AppHangMonitor` (`ApoorvaServices/Observability`) runs a background thread that pings the main queue and checks after 2 s whether it answered. A hang records a non-fatal (`AppHangError`, context `hang`) as soon as it is detected, since the app may be killed before it recovers, and logs `app_hang` (`duration_ms`) once the main thread responds. Started in `AppContainer.init`.
- **Scope:** compiled out on Android, skipped on Debug builds (a paused debugger looks like a hang) and in UI tests.
- **Limits:** the non-fatal's stack is the watchdog's, not the main thread's, so use `lastErrorContext = hang` and the breadcrumbs/log lines before it to find the screen. A suspended app can wake the watchdog first; a 0.2 s re-check absorbs most of that, but a stray false positive is possible.
- **Console:** register `duration_ms` as a custom metric.

## Follow-up: non-fatal coverage for user actions (2026-12-13)
- **Exploration:** only sync, Firestore, auth and `UserService` recorded non-fatals. About 50 view-model `catch` blocks only set `errorMessage`, so failed saves (bill confirm, stock, cashflow, payments) never reached Crashlytics.
- **Decision:** `reportFailure(_:_:)` (`ApoorvaModules/Session/FailureReporting.swift`) logs `<area.action> failed: <ErrorType>` at error level. `CrashReportingLogSink` records error-level entries from the `ui`, `storage`, `app` and `home` categories as non-fatals (`LoggedError`). Sync/network/auth are excluded because their call sites already record the real error, so nothing is reported twice.
- **Covered:** checkout, POS hold/return/session, inventory, stock count, suppliers, money, cashflow, customers, people, orders, warranty, daily summary, onboarding, team.
- **Also covered:** organization, team invites/roles and the sales-report PDF export. Catches that already call `logger.error` (Profile, Receipt, Home, Cashflow list, Customers list, daily cashflow list) reach Crashlytics through the sink as long as their logger category is `ui`, `storage`, `app` or `home`. Grouping in Crashlytics is by call stack, so filter by the `lastErrorContext` key.
- **Idea:** an `action_failed` analytics event (area, action, error type) would give a failure rate per feature in GA4.

## Deferred
`search_used` (the search fields filter on every keystroke; needs a debounce or a commit action first), receipt share/print (`ShareLink` gives no completion callback and there is no printer driver) and `subscribed` (no purchase flow).

## Next steps outside the code
In the Firebase / GA4 console: mark `purchase` as a key event, register the custom parameters (`source`, `payment_type`, `item_count`, `category`, `kind`, `reason`) as custom dimensions, and turn on the BigQuery export.
