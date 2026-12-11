# Admin app (macOS)

Status: requirements approved, not built. Full requirements: the approved plan (`~/.claude/plans/i-also-want-an-harmonic-crayon.md`).

## Decisions
- **Access model:** Firebase client SDK + `super_admin` Firestore rules. No Cloud Functions/Admin SDK.
- **Structure:** separate macOS-only target `admin/` + new library `libraries/ApoorvaAdminCore`; no Skip/Android plugins.
- **v1 scope:** org & user management, data browser/editor, migration & data repair, app-wide analytics/reports.

## Phase 1 status
- `libraries/ApoorvaAdminCore` added (macOS 14 only): `AdminEnvironment`, `AdminAccessPolicy` + tests. `scripts/build.sh` auto-discovers it. Builds and tests pass. It declares `.iOS(.v17)` alongside macOS because build.sh/CI use an iOS simulator and the dependencies need iOS 17 (a macOS-only package defaults to iOS 15 and fails).
- `firebase/firestore.rules.superadmin-draft`: super_admin additions only. **Not deployable**: live rules must first be exported from the console to `firebase/firestore.rules`, then merged and diffed. Also must confirm the live `users/{uid}` rule blocks self-editing `role`.
- Rules emulator tests are deferred until the live baseline is exported.
- `scripts/build.sh ApoorvaAdmin build` builds `admin/` for macOS (special-cased in the script: dir `admin/`, destination `platform=macOS`). It passes. Not run yet.
- Firebase Performance has no macOS slice, so `ApoorvaServices` failed to compile for macOS. `FirebasePerformanceMonitoringService.swift` now uses a no-op backend under `#if os(macOS)`; iOS/Android unchanged. Other macOS gaps in the Services/Firebase stack may surface at runtime.
- App shell written: `admin/` is a macOS-only SwiftPM executable (`admin/Package.swift`; open in Xcode, run "My Mac"). Sign-in gate logic is `AdminSessionModel` in ApoorvaAdminCore (tested with `FakeAuthService`/`FakeUserService`); views are in `admin/Sources/ApoorvaAdmin/Views`. Sidebar sections are placeholders tagged with their delivery phase.
- Environment comes from `APOORVA_ADMIN_ENV` (default `emulator`, so a bare launch can't touch live data). Firebase plist is not bundled: put `GoogleService-Info-<env>.plist` in `~/Library/Application Support/ApoorvaAdmin/` or set `APOORVA_ADMIN_FIREBASE_PLIST`. A macOS app may need its own registration in the Firebase project; unverified.
- Not wired into `scripts/build.sh` (it only builds `libraries/*`) or CI yet. The environment switcher is env-var only; an in-app switcher is still open.

## Phase 2 status (org & user management + audit) — written, not built or run
- Services in ApoorvaAdminCore work on raw `StoreDocument`s (not the `Organization`/`AppUser` models) so messy legacy docs still list: `AdminOrgService`, `AdminUserService`, `AdminAuditService`, wired by `AdminServices`.
- **Every write:** checks `AdminWriteGate` (read-only mode, enforced in the services, not just the UI) → requires a reason → writes an `adminAuditEvents/{id}` doc with before/after → only then updates the target. Admins can't change their own role/disabled flag.
- Single global audit stream `adminAuditEvents` (top-level, append-only in the rules draft) instead of per-org `auditEvents`.
- Org status is read case-insensitively and written capitalised (`Suspended`) to match live `Active`. **Nothing in the apps enforces suspended/blocked yet** — setting it only records the state; app-side gating is a follow-up.
- "Disable user" = `users.isDeleted` soft flag. Does the app actually block sign-in for it? Unverified.
- Prod needs the org name typed to confirm a status change (view-level). Audit log reads the whole collection and sorts client-side (store has no order/limit); needs a paged query before it grows.
- Added `StoreDocument.date(_:)` to ApoorvaServices (lenient Timestamp/Date/epoch reader).
- Not done from phase 2: org detail with stores/usage, create org, invites view/revoke, password reset, support sessions, move/merge users.

## Memberships section (assign users ↔ orgs) — written, not built or run
- Sidebar "Memberships" (By Organization / By User): lists the users of an org or the orgs of a user, with add and remove. `AdminMembershipService` (ApoorvaAdminCore) + `MembershipsViewModel` + `MembershipsView`.
- Membership has no subcollection (docs/12), so add/remove keeps three fields on `users/{uid}` in step like `MemberInviteService`: `assignedOrgIds` (`StoreArrayUnion`/new `StoreArrayRemove`), `assignedOrgs` snapshots (rewritten filtered, because `arrayRemove` needs an exact match and the accentColor may differ), and `orgMembership.{orgId}` (written / `deleteField`). Legacy `users.role` is never touched; removing the user's selected org also clears `selectedOrganization`.
- Audited as `membership.add` / `membership.remove` (reason required, read-only gate, self-removal blocked). Adding records org role (default cashier; owner allowed with a warning). Not undoable from the audit log.
- Remove asks via a confirmation dialog rather than the typed-org-name used for status changes. Snapshots added by the console use the default accentColor `#FF5733`.

## Data Browser validation (red = missing/wrong) — written, not built or run
- `AdminDocumentValidator` + `AdminSchemas` (ApoorvaAdminCore/Validation) check a doc against per-collection rules; the Data Browser shows a red row (icon, ID, preview), red field/type/value with the reason, red "(missing)" placeholder rows for absent required fields, a doc-level banner, an "Only invalid" toggle and a count. Validated on the loaded page only (100 docs); unknown collections and extra fields are never flagged. Read-only: it writes nothing.
- **Rule:** a doc is wrong when either app would fail to decode it or silently default a field. Swift decoders are lenient (`try?`), so bad legacy data is otherwise invisible. Enum sets reuse the `ApoorvaModels` `allCases`.
- **Schema sources:** docs/12 + `ApoorvaModels`, and the production Flutter app on GitHub `manikantanandam/apoorva_app` (`main`; not on disk, `Documents/apoorva_app` doesn't exist). The Flutter app has no cashflow, dailyCashflowSummaries or held-bill code, so those follow the Swift models only.
- **Dart vs Swift findings:** Dart held bills are `drafts`, Swift's are `heldBills` (never shared). Dart also writes `organizations/{org}/users`, `transfers` and an `accounts` subcollection that Swift ignores. Dart role `support` isn't a Swift `AppUserRole` (decodes as `standard`); accepted by the validator. `customers.birthday` is an "MM-DD" string in Dart and a Date in Swift (flagged). Dart requires fields Swift defaults (inventory `name/currentStock/billMachineNumber/isHotkey`, all sale fields), so Swift-written docs missing them break Dart. Dart-created users lack `assignedOrgIds`, so membership queries miss them (flagged as a doc-level issue). `*InMs` fields are written in seconds; values above 1e11 are flagged.

## Admin app is a macOS-only Xcode project (replaces the SwiftPM executable)
- `admin/ApoorvaAdmin.xcodeproj` (hand-written, `plutil`-valid, **not yet opened in Xcode or built**): one macOS app target, `SDKROOT = macosx`, `SUPPORTED_PLATFORMS = macosx`, so it can never be built for iOS. Why: the SwiftPM executable was built for the iPhone destination when the workspace was open (iOS 15 default → "requires iOS 17" errors).
- Sources are a Xcode 16+ synchronized folder (`admin/Sources/ApoorvaAdmin`): new files are picked up without editing the project. Depends on local packages ApoorvaAdminCore/Services/Models, ManiLogger 1.2.1, firebase-ios-sdk 12.19.2 (FirebaseCore/Auth/Firestore).
- Not sandboxed (internal tool, `ENABLE_APP_SANDBOX = NO`) so the Firebase plist in `~/Library/Application Support/ApoorvaAdmin/` resolves to the real home folder; ad-hoc signing (`CODE_SIGN_IDENTITY = -`), bundle id `com.apoorva.admin`. Revisit before distributing.
- Shared scheme `ApoorvaAdmin` sets `APOORVA_ADMIN_ENV=emulator` (edit the scheme to switch). `app/Project.xcworkspace` references the project; `admin/Package.swift` is removed. `scripts/build.sh ApoorvaAdmin build` still works (builds the project in `admin/` for macOS).

## Running the console (verified on the debug project, 2026-12-11)
- Environments reuse `AppEnvironment` (debug/production) from ApoorvaEnvironment; `AdminEnvironment` is a typealias. Plists are the iOS app's `app/Darwin/GoogleService-Info-{debug,production}.plist`, referenced from the project and bundled (gitignored, so a fresh checkout needs them). Choice persists in `AdminEnvironmentStore`; first launch is debug; production starts read-only.
- Switching = save choice + sign out + relaunch (Firebase can't be re-pointed in-process). Settings and Profile live in the sidebar "Account" section; the login screen has the same switcher.
- **Signing:** team `7K6Z7HB495`, bundle id `com.apoorva.app` (must match the plist or API-key bundle restrictions may block requests). Entitlements: `keychain-access-groups` (without it Firebase Auth fails with keychain -34018 and never reports), `network.client`, and `disable-library-validation` (Xcode builds the SPM frameworks with a different signature than the app; hardened runtime otherwise refuses to load them).
- Xcode asks to trust the `skipstone` plugin: ApoorvaServices → skip-firebase → skip puts it in this app's graph. Click "Enable Plugin" (build.sh skips the check).

## Visual redesign ("beautify") — planned 2026-12-11
- Explored: all 10 `admin/Sources/ApoorvaAdmin/Views/*.swift` files were plain stock SwiftUI (`Table`/`Form`/`List`, raw system colors, no design tokens, no shared components, zero animation); only 3 tiny one-off views existed (`EnvironmentBadge`, `ErrorBanner`, `StatCard`), each duplicated locally per file. Also checked `ManiSwiftUIComponents` (the main app's design-system library) as a possible reuse target.
- **Decision: do not adopt `ManiSwiftUIComponents` in the admin app.** It depends on `skip`/`skip-fuse-ui` (Android-coupled); pulling it into this Skip-free macOS target would contradict the "Structure" decision above. Instead, build a small, self-contained, native-SwiftUI-only design kit under a new `admin/Sources/ApoorvaAdmin/DesignKit/` folder (theme tokens, card/badge/button/KPI-tile/banner/phase-stepper/diff-row components, named animation constants), with zero new external dependencies.
- **Chosen theme:** adaptive light + dark (follows macOS system appearance), indigo/blue accent. macOS 14.0 deployment target confirms materials, `NavigationSplitView`, Swift Charts (already used in `ReportsView.swift`), and `.contentTransition(.numericText())` are all safely available.
- `docs/04-ui-design.md`'s "v1 design-frozen" rule was checked and does not apply here — it governs the main consumer app's design language; this macOS console has no corresponding mockups and already diverges by design (see above).
- Visual-only change: no edits to `libraries/ApoorvaAdminCore` or `admin/Sources/ApoorvaAdmin/Composition/`. No automated UI test exists for this target (`scripts/ui-test.sh` covers the iOS/Android consumer app only) — verification is manual, building `admin/ApoorvaAdmin.xcodeproj` in Xcode and visually walking every screen in both light and dark appearance. Full plan: `~/.claude/plans/beautify-the-apporva-admin-glittery-rainbow.md`.
- **Bug found:** `AdminContainer` didn't keep its `UserService`; its deinit cancels the auth-listening task, so Auth reported a user but no session ever resolved (endless spinner). The container and `AdminSessionModel` now both retain it. The model also times out (10 s) instead of spinning forever.
- Access needs `users/{uid}.role == "super_admin"`. `admin` is the normal shop-owner role in the data, so it is deliberately not accepted.
- The debug project's live rules already let this user list all organizations without the super_admin draft being deployed, i.e. they look permissive. Rules still need exporting and reviewing; write access is unverified.

## Phase 5 status (app-wide reports) — written, not built or run
- **Server-side aggregation, not downloads:** `FirestoreStoring.aggregate(collection:query:sumFields:)` returns a count and sums computed by Firestore (billed ≈ 1 read per 1,000 index entries). `FirebaseFirestoreStore` uses `AggregateField.count()/sum()` (Apple); the protocol default and the Android build fall back to reading documents (`aggregateByReading`). `InstrumentedFirestoreStore` forwards it and records the cost. New `StoreCondition.dateRange` and `.equalsString`; `filters(for:)` is now a `flatMap` since a range is two filters. The aggregate API names in 12.19.2 were written from memory — confirm on first build.
- **Report** (`AdminReportsService.platformReport`): per organization, bills (count) and revenue (`sum(netPayable)`) for `timestamp` within the period and the equally long previous period; org status counts; new orgs; user counts per role (+ "other" for missing/legacy roles). Sales are queried in chunks of 8 orgs; an org whose query fails shows zeros and a warning instead of failing the report. Cost ≈ 2 aggregations per org + 5.
- **Revenue is gross:** cancelled bills are included. Excluding them needs `status == Cancelled` + a `timestamp` range, which Firestore only allows with a composite index (not tracked in the repo). Add the index, then subtract.
- Only sales whose `timestamp` is a real Timestamp are counted; legacy string/number timestamps are invisible to the range query (the migrations screen can convert them).
- UI: Reports screen — period picker (7/30/90 days, this/last month), stat cards (revenue with Δ vs previous, bills, active orgs, new orgs, users), single-series top-orgs bar chart (no legend, thin rounded bars, recessive grid, hover shows the value), per-org table as the text alternative, CSV export (`fileExporter`). Currency formatted as INR (assumed).
- Not done: PDF export, saved/scheduled reports, DAU/MAU and feature-flag adoption (need Analytics/BigQuery, see analytics.md), per-org drill-down, cancelled-bill split, integrity scanner.

## Phase 4 status (migration & repair) — written, not built or run
- A migration is a **pure function document → edits** (`AdminMigration`), so a fixed document yields no edits: idempotent, and a partly finished run is resumed by scanning again.
- Flow (`AdminMigrationService`): **scan** (dry run: pages of 300 by document id via `StoreQuery.startAfterDocumentId`, capped at N docs as a cost guard, writes nothing) → **apply** (reason + write gate, JSON **backup written before the first write**, `migration.apply` audit event, document-by-document writes with a throttle pause every 25 docs, each re-checked against what the scan saw so changed docs are skipped, `migration.finish` event; cancellable) → **rollback** (restores `before` only where the doc still holds what the run wrote; skips edited docs; marks the backup rolled back; audited).
- Backups are local JSON in `~/Library/Application Support/ApoorvaAdmin/backups/<environment>/<runId>.json` (typed snapshots, same scheme as audit undo). Per-document audit events are not written (thousands); the run-level events reference the run id.
- Built-ins: **Add missing field** (additive backfill) and **Text dates → Timestamp** (console-style `31 March 2026 at 19:53:12 UTC+05:30` and ISO 8601; numbers deliberately untouched because fields like `dailyCashflowSummaries.updatedAt` are numbers by design). Scope: a top-level collection, one org's collection, or a collection across all orgs.
- **Deliberately not built:** `*InMs` seconds→ms (the apps currently read those as seconds, so "fixing" the data would break them — needs an app-side decision first), customer dedupe, and the integrity scanner (needs the exact reference field names between sales/customers/ledger/stock; report-only first).
- UI: Migrations screen (choose → dry run with counts and sample diffs → reason → apply; production needs typing MIGRATE; backups list with Roll Back, production needs typing ROLLBACK).
- Store: `StoreQuery.startAfterDocumentId` (Apple only, document-id cursor). Android build ignores it.

## Phase 3 status (data browser & editor) — written, not built or run
- `AdminFieldValue` types every field by raw type (string/int/double/bool/timestamp/null/array/map; GeoPoint/bytes/refs read-only). Bool vs number uses the CFBoolean check (an integer 0/1 is not a bool); a number is never shown as a timestamp (legacy `*InMs`/epoch fields).
- Edit flow = **plan (diff, read-only) → apply (reason, gate, optimistic conflict check against the planned `before` values, audit, then write)**. Undo reverses an audited edit from typed snapshots stored on the audit event (`undo` field) and is refused if any touched field changed since; undo is itself audited and undoable.
- **Sync bookkeeping:** every edit also bumps `updatedAt` (type-preserving: legacy docs store a number, a Timestamp would break their delta queries — see sync.md) and, for `organizations/{org}/{col}/{doc}`, `serverUpdatedAt`; otherwise the apps' delta sync would never see the edit. Top-level docs only touch `updatedAt` if present.
- Soft delete/restore = `isDeleted` flag via the same flow. Field `id` and names containing `.` or `/` can't be edited.
- ApoorvaServices: `StoreQuery.limit` (ignored on Android build), `StoreSentinel.deleteField` (FieldValue.delete, non-Android), `StoreDocument.timestampValue(of:)`. The browser never loads a whole collection: pages of 100, "Load more" re-queries with a larger limit (no cursor yet, so reads grow per click).
- Not done: create document, bulk edit with preview, collection-group search, JSON export, cost/read estimate. Timestamps edit at millisecond precision; undo restores timestamps to ms (sub-ms of the original is lost).

## Findings
- All `libraries/*` already declare `.macOS(.v14)`.
- `docs/10` already specs a Platform console (screens 121–129) and org lifecycle `trial → active → suspended → blocked → deleted`. Docs 08/10 are stale (`orgs/`, claims); `docs/12` is the live model.
- `firestore.rules` is not tracked in the repo (docs/12 §11). Tracking it plus emulator tests is the first blocker.
- Sales Reports PDF export uses UIKit (`SalesReportsViewModel.swift`); macOS needs an AppKit/PDFKit path.
- Reports read local SQLite via `SaleRepositoryProtocol`; cross-org reports need direct Firestore aggregation.
- `ApoorvaModules`/`AppCore` pull in Skip deps; the admin app should avoid them or extract shared report logic.
- Stub: `ApoorvaModules/.../Admin/AdminHomeView.swift`.
