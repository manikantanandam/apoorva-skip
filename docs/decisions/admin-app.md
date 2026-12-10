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
