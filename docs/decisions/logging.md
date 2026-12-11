# Logging

**Date:** 2026-11-13
**Context:** The Developer Settings Logs screen existed but nothing wrote to its `LogBuffer`; ~130 ad-hoc `print()` calls were scattered across modules (a few dumped account names/balances). Goal: one logger feeding the Xcode console and the Logs screen, plus a plan for remote extraction (bug fixing, user journey, cost).

## Exploration
- `LogBuffer` lived in `ApoorvaEnvironment/DeveloperTools.swift`; only `DeveloperSettingsViewModel` read it. Nothing appended.
- `ApoorvaEnvironment` isn't a dependency of Services/Repository/OfflineStorage; `ApoorvaUtilities` is the remote versioned library (a change means a release cycle).
- `CrashReportingServicing.log(_:)` already existed but had no callers.
- `docs/06` §4 already specified `os.Logger` categories, levels and the no-PII rule.

## Decision
- New local zero-dependency package `libraries/ApoorvaLogging` at the bottom of the graph: `AppLogger`, `LogEntry`/`LogLevel`/`LogCategory`, `LogSink`, `LogSinks` registry, `LogBuffer` (moved here), `FileLogSink`.
- **Singleton exception:** `LogSinks.shared` is a process-wide registry. Logging is cross-cutting, like `os.Logger`; injecting a logger into every type would touch every initializer. Sinks are still built and registered by `AppContainer`.
- Call sites use a file-scope `private let logger = AppLogger(category:)`, not a static on the type, because some types are generic or actors.
- `CrashReportingLogSink` lives in AppCore so Firebase stays out of `ApoorvaLogging`. It forwards warning+ only.
- `ApoorvaEnvironment` gained `platforms: iOS 17 / macOS 14` because it now depends on `ApoorvaLogging`.
- `app/Darwin/Sources/Main.swift` keeps its single `print` because the Xcode app target doesn't link `ApoorvaLogging` directly.
- Remote extraction is phased (see `docs/06` §4): Phase 2 on-demand gzip upload to Firebase Storage gated by Remote Config; Phase 3 journey events to BigQuery and an aggregated daily `firestore_usage` event for cost.

## 2026-11-13 update — Logs screen filters
- Added category chips (multi-select; empty = all; each shows a count), time range (5 min / 15 min / 1 hour / All), search highlighting, an "N of M" result count and a Reset button.
- Category counts ignore the category selection but respect level, time and search, so each chip shows what selecting it would add.
- The screen still reads only the in-memory buffer for the current session. Reading the log file for earlier sessions was deferred because it adds parsing and a session filter.
- The view model takes `now: () -> Date` so time-range tests are deterministic.
- The filter chips were replaced with a dropdown `Menu` behind a filter icon next to `ManiSearchField`, pinned with `safeAreaInset`. The chips sat together in a single `List` row, and SwiftUI `List` fires every button in a row on one tap, so tapping one chip selected all of them. Categories are `Toggle`s with `menuActionDismissBehavior(.disabled)`, so the menu stays open while you pick several.
- List rows show at most 5 lines of the message, so long entries such as a future dump of every Remote Config flag stay short. Tapping a row opens `LogDetailView`, which shows the full message (selectable), the metadata, and Share/Copy buttons. It uses an inline `NavigationLink`, like the other developer tools, not a coordinator route.

## 2026-11-13 update — extracted to the ManiLogger repo
- `libraries/ApoorvaLogging` and the Logs/Log detail screens moved to a new public repo, `manikantanandam/ManiLogger` (`Libraries/ManiLogger`, `v1.0.0`). apoorva-skip consumes it as an exact-pinned remote dependency registered in `scripts/library-registry.json`, so `toggle-library.sh local|remote ManiLogger` works like it does for the other libraries.
- It ships as a single product that depends on ManiSwiftUIComponents (the user's choice), so the lower modules now pull in ManiSwiftUIComponents transitively. `Core/` stays SwiftUI-free in case it is split into its own product later.
- `LogCategory` is now an open struct with built-in statics, so apps can add their own categories. The filter state moved from `DeveloperSettingsViewModel` into `LogViewerViewModel`, which `DeveloperSettingsViewModel.logViewer` exposes.
- After the extraction, Xcode reported `Missing package product 'apoorvalogging_ApoorvaLogging.ApoorvaLogging'` against `app/Package.swift`. No source referenced the old package; the stale reference was in the cached build graph (`DerivedData/Project-*/Build/Intermediates.noindex/XCBuildData/*/manifest.json`). Fix: quit Xcode, delete that DerivedData folder and `app/.build`, then reopen and resolve packages.
- The UIKit Copy button was dropped to follow ManiSwiftUIComponents' Skip-portability rules; ShareLink already offers Copy.

## 2026-11-13 update — ManiLogger v1.1.0
- The level filter is back as a segmented control (DEBUG / INFO / WARN / ERROR) and the time range is a chip row (5 min / 15 min / 1 hour / All). Both sit in the pinned header under the search bar, outside the `List`, so the earlier bug where every chip fired on one tap can't happen. The filter-icon dropdown now holds only categories.
- `scripts/library-registry.json` is bumped to `1.1.0`.

## 2026-11-27 update — local path pins broke CI (PR #110)
- `feature/sync-screen` shipped six `Package.swift` files with `.package(path: "../../../Libraries/ManiLogger")` (marked TEMPORARY). CI has no sibling `Libraries/` checkout, so every module test failed with `xcodebuild` exit 74 "Could not resolve package dependencies … ManiLogger doesn't exist".
- The app needs unreleased ManiLogger Android work (skipstone plugin, unconditional SkipFuseUI, optional `AppLogger` subsystem), merged as ManiLogger PR #5 and tagged `v1.2.0`; the registry is bumped and consumers toggled to remote.
- `v1.2.0` is unusable as a remote pin: its manifest depends on ManiSwiftUIComponents `branch: "feature/android-support"`, and SwiftPM rejects a stable-version package that depends on a branch. `ApoorvaModules` also still uses a local path to ManiSwiftUIComponents. Order that works: release ManiSwiftUIComponents `v1.3.0` (Android work) → ManiLogger `v1.2.1` pinning `from: "1.3.0"` → bump both in the registry and toggle remote.
- Done: ManiSwiftUIComponents `v1.3.0` (PR #8); ManiLogger PR #6 pins it `from: "1.3.0"` for `v1.2.1`; registry and all consumer manifests moved to `1.3.0` / `1.2.1`. `v1.2.0` is left in place but should not be pinned.
- Before tagging a library, check its manifest has no `branch:` or `path:` dependencies.
- Always run `toggle-library.sh status` (full output) before pushing; any `local` row will break CI.

## Why
- A bottom-of-graph package lets every module log without a release of the remote utilities library.
- File sink now = Phase 2 upload only needs a gzip + Storage upload step, no logging changes.
- Firestore was rejected as a log store because it bills per document write, which works against the cost goal.

## 2026-12-11 update — decode failures were invisible
- Symptom: "No organization available" persisted after the user fixed `users/{uid}`. `AppUser.init(from:)` decodes every field with `try?`, so a malformed `selectedOrganization` (missing/non-string `orgId` or `name`) became nil and the phase reducer chose `.noOrganization`.
- Why Firebase showed nothing: `CrashReportingLogSink` only attaches warning+ lines to a crash or non-fatal report, and nothing emitted either, so the log lines had nowhere to appear.
- `UserService.decodeProfile` now reports a whole-document failure, or a present-but-nil `selectedOrganization`, three ways: `logger.error`, `CrashReportingServicing.recordNonFatal`, and the `decode_failed` analytics event (`model`, `field`, `reason`; never the message).
- `UserService` takes optional `analytics`/`crashReporting` (wired in `ServicesContainer`). `ApoorvaModels` can't log (no logger dependency), so detection lives in the service layer.
- `sync_failed` already had a non-fatal (`SyncEngine`, context `sync.<key>`). `InstrumentedFirestoreStore` now also records a non-fatal per failed call (context `firestore.<operation>.<collection>`), wired via `crashReporting:` in `ServicesContainer`.
- Analytics params (`reason`, `collection`, `operation`) must be registered as event-scoped custom dimensions in GA4 to appear in reports; done 2026-12-11, not retroactive.
- Open: other lenient decoders (DAOs, other services) still swallow errors; extend the same pattern when touched.
