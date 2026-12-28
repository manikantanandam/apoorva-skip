# Sync status screen and delta-sync fixes

**Date:** 2026-11-25
**Context:** The Sync status route (Home sync chip → `GlobalRoute.sync`) was a placeholder, and today's data (day balances, other devices' entries) wasn't showing up.

## Exploration
- `SyncEngine` (`ApoorvaRepository/Sync/SyncEngine.swift`) already tracks per-collection `SyncStatus` in memory; `AppCoordinator.syncAll` runs it on `.ready` and on foreground (`MainView` scenePhase). Home pull-to-refresh only reloaded the local cache.
- **Root cause:** `DailyCashflowSummary.updatedAt` is a `TimeInterval`, so Firestore stores it as a number. The delta query used `.greaterThan(field:date:)` (a `Timestamp` filter). Firestore never matches across types, so after the first full sync no new day summary was ever downloaded. The test mock accepted `Date` values, which hid this.
- `DailyCashflowSummaryRepository.saveDailyCashflowSummary` skipped the local write ("let sync handle it"), so a new day only appeared through that broken delta.
- Cursors: Cashflow, Held bills and Daily summaries skipped `SyncCursor.overlap` (other repos use it); Daily summaries advanced the cursor with the device's `Date.now`.
- Sync cursors are keyed by table name only, but `AppCoordinator.recompute` already calls `resetAllSyncStates()` on org switch, so that is fine.
- There is no outbox: writes go through the Firestore SDK's own offline queue, so the screen doesn't show a pending-writes count.

## Decision
- New `StoreCondition.greaterThanNumber(field:value:)`; Daily summary delta uses it. Kept the stored field as a number (changing the model to `Date` would break decoding existing docs).
- Daily summary: cursor = newest record's `updatedAt`, read with the overlap window; save also caches locally.
- Cashflow and Held bills delta reads use `SyncCursor.queryStart` (10 min overlap).
- `SyncEngine.syncAll` shares one in-flight pass between overlapping callers; a forced call waits, then runs its own pass. Exposes `isSyncing`.
- `SyncStatusView`/`SyncStatusViewModel` (`ApoorvaModules/Sync/`): overall badge, last sync, per-collection rows (failures first), Sync now, Re-download all (force, with confirmation). It syncs through `AppCoordinator.syncAll` via `ModulesContainer.makeSyncStatusViewModel`, so Home reloads after.
- Home pull-to-refresh now runs `syncAll` first; the sync chip refreshes after every pass and shows "Syncing".

## Why
- Routing manual syncs through the coordinator keeps `syncGeneration`/Home reload and org-phase recompute in one place.
- Statuses stay in memory (not persisted): after a cold launch the first pass fills them within seconds.
- Deferred: pending-writes count (needs Firestore `hasPendingWrites` plumbing), backoff/periodic sync (`sync.interval_sec`).

## Update 2026-11-27: pending-writes count + periodic/backoff sync

**Context:** Picked up both items deferred above.

### Pending-writes count
- No outbox exists, so there's no stored "dirty" flag per record. Firestore's SDK already tracks `hasPendingWrites` per document in its own offline write cache — used that instead of building one.
- `FirestoreStoring.pendingWriteCount(collection:)`: one-shot snapshot listener, counts `metadata.hasPendingWrites`, removes itself on the first callback. Point-in-time only, not persisted — computed on demand (Sync status screen load/manual sync), never during periodic/background `syncAll` passes, so that loop stays cheap.
- New `PendingWritesReporting` protocol. `OrgCollectionRepository<Document>` conforms directly (covers the ~14 collections on the generic path via `OrgCollectionService.pendingWriteCount(orgId:)`). The 6 hand-rolled collections (inventory, customers, sales, heldBills, cashflow, dailyCashflowSummaries) each got their own `pendingWriteCount()` on the repository protocol (default `0` so other fakes/conformers don't break) delegating to a matching addition on their service protocol, and `SyncAdapter` grew an optional `pendingWrites` closure to carry it into the engine.
- `SyncEngine.pendingWriteCounts()` aggregates by `syncKey`; `SyncStatusViewModel`/`View` show the total as "N changes waiting to upload".

### Periodic/backoff sync
- Added the `sync.interval_sec` flag for real: `FeatureFlag.syncIntervalSec` (kind `.number`, default 30) + `AppConfig.number(_:)` (no number-kind flag existed before this).
- `AppCoordinator` runs a cancellable loop while `.ready`: sleeps `backoffDelay(base:failures:)` (pure, testable — doubles per consecutive failed pass, capped at 300s, resets on a clean pass), then calls the existing `syncAll()`. Started on entering `.ready`, stopped on leaving it, paused/resumed with scene-phase backgrounding from `MainView` (separate from the existing one-shot foreground sync).

### Why
- Reused the Firestore SDK's own pending-write tracking instead of an outbox — much less surface area, and accurate per the SDK's own offline queue.
- Kept pending-write computation out of the hot sync path so periodic/background syncs don't open extra listeners on every pass.
- `backoffDelay` is a pure `nonisolated static func` specifically so it's unit-testable without spinning up `AppCoordinator`'s full container graph.

### Fix same day: Sync status screen stuck "Syncing" at "Day closes"
**Symptom:** Overall status and the "Day closes" row stayed on "Syncing" forever.
**Root cause:** `pendingWriteCount(collection:)` was first implemented with a live `addSnapshotListener`, resumed once from inside its own callback. `SyncEngine.pendingWriteCounts()`/`SyncEngine.runAll()` both walk every registered collection sequentially — if a listener never gets its first callback (e.g. offline with nothing cached yet for that path), the `await` never returns and blocks every collection queued behind it in the same pass, which is exactly what "stuck at Day closes" looked like.
**Fix:** Swapped to a one-shot cache-only read — `Query.getDocuments(source: .cache)` — which never waits on the network and can't hang; confirmed `FirestoreSource.cache` and `SnapshotMetadata.hasPendingWrites` exist in the checked-out `skip-firebase` source before making the change.

### Same day: made a future hang like this observable for real users
**Why:** Checked what `SyncEngine` already reports (`AnalyticsEvent.syncCompleted`/`.syncFailed`, `CrashReportingServicing.recordNonFatal`, `PerformanceMonitoringServicing.measure`) — all three only fire on normal return or a caught `throw`. A hang does neither: `measure`'s trace-stopping `defer` never runs, nothing throws for Crashlytics to catch, and `syncCompleted`/`syncFailed` never fire. The bug above would have been completely silent in production; we only found it because the user was watching the screen live.
**Decision:** `SyncEngine` now races every `sync(force:)` and `pendingWriteCount()` call against a deadline (`timeoutSeconds`, default 45s) using `withThrowingTaskGroup`, via a new `SyncTimeoutError`. A timeout now behaves like any other failure — `recordNonFatal(context: "sync.<key>")`/`"pendingWriteCount.<key>"` fires, and `sync(force:)` timeouts additionally log a new `AnalyticsEvent.syncTimedOut(collection:afterSeconds:)` (distinct from `.syncFailed` so dashboards can tell "it broke" apart from "it hung"). `pendingWriteCounts()` treats a timed-out collection as `0` and keeps going instead of stalling every collection queued behind it.

## Update 2026-12-26: remote visibility into the delta-sync cutoff

**Problem:** On production the user could not see sales newer than Dec 11, with no alert, Analytics event or Crashlytics non-fatal. A delta pull that succeeds but fetches nothing (stale cursor) fires none of `syncFailed`/`syncTimedOut`/`recordNonFatal`, and the per-repository cursor logs were `info`-level raw epochs that never left the device (`CrashReportingLogSink.minimumLevel = .warning`).
**Exploration:** Checked Firestore in the console: `apoorva-production` holds the real org (newest `cashflow` entry 26 Oct 2026; only Dec 11 record is an admin-console audit event); `apoorva-4ad68` holds only two test `messages` docs, so it isn't the live data. Environments pick their own plist (`GoogleService-Info-debug` / `-production`, `AppEnvironment`), so which project a build talks to depends on the environment, not one plist. Root cause of the missing data is still open — suspected local-only data that never uploaded or a stale cursor.
**Decision:**
- `AnalyticsEvent.syncCompleted` also sends `completed_at`, `last_success_at` (ISO-8601 and `_ms` epoch) and `force`, so the last good sync is checkable in Analytics.
- `SyncStorage` is the single choke point every repository uses for its cursor, so it logs each read/advance with ISO dates and calls an optional `CursorObserver` (keeps `ApoorvaOfflineStorage` free of any dependency on `ApoorvaServices`). `AppContainer` wires `SyncCursorCrashKeys`, which mirrors all cursors into one Crashlytics custom key `sync_cursors` (one key, not one per collection, because of Crashlytics' 64-key limit) plus a Crashlytics log line per read/advance. Delta pulls query from `cursor - SyncCursor.overlap` (10 min).
- `SalesRepository.sync` logs mode (delta/full), stored cursor, query start and newest fetched date.
- Fixed the shared scheme's launch argument (`FIRAnalyticsDebugEnabled.` -> `-FIRAnalyticsDebugEnabled`), which Firebase ignored, and enabled analytics collection in debug builds too (the debug plist targets the debug project) so DebugView works.
**Why not a non-fatal per sync:** Crashlytics keeps only ~8 non-fatals per session and they feed issue alerts; `sync_completed` in Analytics already covers every pass. A non-fatal for anomalies only (stale pass, or an empty delta pull with an old cursor) is the suggested follow-up, not yet built.

## Update 2026-12-26 (later): root cause of the stuck sales sync, and freshness reporting

**Symptom:** production sales stopped at 11 Dec; every delta pull logged `fetched 0`, with no error, event or non-fatal.
**Ruled out (verified):** wrong project (`apoorva-production` holds the sales, newest 26 Dec), UTC/timezone change (none in code; stored values are real Timestamps), cursor jump (cursor 11 Dec 11:30Z, query start 11:20Z), decode failures (none), local cache (`fromCache=false`), a hung pass (`syncAll` returned), the v1->v2 *data* migration (none run; the schema versions in `docs/12` are documentation only). The same `timestamp > 11:20:23Z` filter run in the Firestore console returned today's sales.
**Root cause:** `SaleService`, `CustomerService` and `InventoryItemService` pull deltas with a 3-way OR (`timestamp` / `updatedAt` / `serverUpdatedAt` > cursor). Firestore adds an implicit `orderBy` for every inequality field in an OR query, so a document missing *any* of those fields is dropped even if it matches another branch. Legacy v1 (Flutter) sales carry only `timestamp` (no `updatedAt`, no `serverUpdatedAt`, both v2 additions), so every sale written by v1 after the last v2 write was invisible. Log proof: `getDocuments … matchAny=true conditions=3 raw=0 fromCache=false`.
**Decision:** `FirebaseFirestoreStore.getDocuments` runs each condition of a multi-condition OR (`matchAny`) as its own query and unions the results by document id (sorted by id), so the fix covers sales, customers and inventory at once. Cost: one query per branch per pass, and a doc matching several branches is read more than once. `aggregate` still uses the combined OR (admin reports only), so it has the same blind spot. Every `getDocuments` now logs `raw=<n> fromCache=<bool>` at **info** (production drops debug logs, which hid the earlier per-fetch line).
**Why analytics didn't catch it:** a successful query returning 0 documents looked identical to "no new data": `sync_completed` carried only failure counts, and `firestore_usage` reports `max(1, count)` reads, so empty reads looked like one document. Why `sync_completed` itself never showed in DebugView is still unexplained.
**Freshness reporting:** `SyncEngine` takes an optional `passObserver` called after each pass. `SyncCursorCrashKeys` (shared via `ServicesContainer.syncCursorTracker`) counts cursor reads vs advances per pass and logs `sync_freshness` (`advanced_count`, `empty_count`, `oldest_empty_cursor_age_h`, `stale_count`, `watched_cursor_age_h`). When a watched entity (`Sale`, an unverified SQL entity name) pulls nothing and its newest record is older than 72h it records one `StaleSyncCursorError` non-fatal (`sync.stale.Sale`) per session. A collection that throws counts as "empty". Register the new parameters as Analytics custom definitions before expecting them in reports.
**Follow-ups, not done:** tests for the union and the staleness check; make `firestore_usage` report real counts; consider backfilling `updatedAt`/`serverUpdatedAt` on v1 docs, or dropping the OR for single-field `timestamp` plus separate edit queries.

