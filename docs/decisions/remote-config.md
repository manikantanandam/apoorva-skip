# Firebase Remote Config: standalone service, feeds FlagResolver's app layer, local-only dev overrides

**Date:** 2026-11-10
**Context:** `docs/05-feature-flags-and-config.md` specifies the app level of the flag precedence chain (App → Org → Store → Role) should come from Firebase Remote Config. No Remote Config integration existed yet; `docs/07-build-ci-cd.md` §7a already listed "Remote Config fetch now" as a planned developer tool.

## Exploration
- The only built app-level config service, `PlatformConfigService` (`ApoorvaServices/Platform/`), deliberately uses Firestore instead of Remote Config ("so the Apoorva console can edit it") — it is not a Remote Config implementation and isn't being replaced.
- `AppSession.resolution(of:)` (`ApoorvaModules/Session/AppSession.swift`) already called `FlagResolver.resolve(_:app:...)` with `app: platform.flags` (Firestore), so the "app" layer existed but had no Remote Config source wired in.
- The local-override pattern already exists end-to-end for flags: `DeveloperTools`/`DeveloperToolsProtocol` (UserDefaults-backed, `ApoorvaEnvironment`) → `DeveloperSettingsViewModel` → `FlagOverridesView`, gated by `#if DEBUG` in `AppContainer`.
- `ServicesContainer`/`AppContainer` use plain one-line lazy composition with no DI framework; cross-cutting debug behavior (like developer overrides) is composed at the `AppContainer` level, not inside the services themselves.

## Decision
- Added `RemoteConfigServicing` as a standalone, provider-agnostic protocol (`ApoorvaServices/RemoteConfig/`), with `FirebaseRemoteConfigService` and `NoOpRemoteConfigService` implementations — mirrors the existing `AnalyticsServicing`/`FirebaseAnalyticsService` shape so the concrete provider can be swapped without touching call sites.
- `AppSession.resolution(of:)` now overlays the requested flag's Remote Config value onto `platform.flags` before calling `FlagResolver.resolve`, making Remote Config authoritative for the flag catalogue specifically, without discarding other Firestore-set app flags or replacing `PlatformConfigService`'s broader role (min app version, sign-in methods, plan limits).
- Remote Config's compiled defaults are generated from the existing `FeatureFlag` catalogue (`FeatureFlagRemoteConfigDefaults.make()`) instead of duplicating the flag list.
- Local dev overrides for Remote Config live in `DeveloperTools.remoteConfigOverrides: [String: String]` (new, mirrors `flagOverrides` exactly) — local-only, never synced, debug-build only.
- `DebugRemoteConfigOverrideService` (new, lives in `ApoorvaAppCore` since it needs both `ApoorvaServices` and `ApoorvaEnvironment` types) decorates the real service with those overrides; composed only under `#if DEBUG` in `AppContainer.resolvedRemoteConfigService`, same gating pattern as `makeDeveloperSettingsViewModel()`.
- Dev UI extends the existing `FlagOverridesView`/`DeveloperSettingsViewModel` with a "Remote Config overrides" section and a "Fetch now" button, rather than a new standalone screen.

## Why
- Keeps Remote Config swappable/testable (closed `RemoteConfigDefaultValue` enum, no Firebase types leak into the public protocol) while still satisfying doc 05's intent that the app layer comes from Remote Config.
- Avoids relitigating or duplicating `PlatformConfigService`'s Firestore-based role.
- Reuses the existing `DeveloperTools`/`AppContainer` debug-override composition pattern instead of inventing a new one.

## Update 2026-11-11: catalogue-driven Developer Settings display

**Problem found:** the freeform "add any key/value as an override" UI above meant that creating a new parameter in the Firebase console (e.g. `min_app_version`) never showed up in Developer Settings — that screen only ever listed overrides a developer had manually typed in, never the actual set of keys the app knows about or their live remote values. There was also no single local source of truth for "what keys does the app expect" to create the console parameter against.

**Decision:**
- Added `RemoteConfigCatalog` (`ApoorvaModels/Access/RemoteConfigCatalog.swift`): the single local list of every Remote Config key the app knows about, each with a `kind` (`bool`/`string`/`number`) and compiled default. It's `FeatureFlag.allCases` (bool, already resolvable via `FlagResolver`) plus `nonFlagKeys` — app-level-only values that skip the org/store/role hierarchy entirely, matching docs/05's own catalogue table where some rows are explicitly "App only". `min_app_version` (string) was added here as the first non-boolean example.
- Workflow going forward: declare the key in `RemoteConfigCatalog` first, then create the matching parameter (same key, same type) in the Firebase console. `RemoteConfigCatalogDefaults.make()` (renamed from `FeatureFlagRemoteConfigDefaults`) seeds Remote Config's compiled defaults from this catalogue, so the app is safe even before the console parameter exists.
- `DeveloperSettingsViewModel.remoteConfigRows` now builds one row per catalogue entry showing the live remote value and, if a local override is set, the override value with `isOverridden == true` — `FlagOverridesView` renders an "Overridden" badge and a per-row clear action. The freeform add-any-key UI was removed.
- `DeveloperSettingsViewModel` now reads the *undecorated* `servicesContainer.remoteConfigService` (not the `DebugRemoteConfigOverrideService`-wrapped one) so it can show the true remote value separately from any override — `AppSession`/production app behavior is untouched and still reads through the override-aware decorator.
- **Explicitly out of scope:** `min_app_version`'s actual consumer (`SessionPhase.forceUpdate`) still reads Firestore `PlatformConfig.minAppVersion`, not this new Remote Config key. Repointing that consumer at Remote Config is a separate follow-up. Other docs/05 "App only" numeric keys (`sync.batch_size`, `plan.trial_days`, etc.) weren't added to the catalogue since nothing reads them from Remote Config yet — add them the same way when needed.

## Update 2026-11-11 (later): `FeatureFlag` is the sole source of truth; added object-shaped (version-gate) flags

**Decision:**
- `RemoteConfigCatalog.nonFlagKeys` was removed. `min_app_version` moved into `FeatureFlag` itself (`case minAppVersion = "min_app_version"`), which now carries a `kind` (`bool`/`string`/`number`/`versionGate`) and per-kind compiled defaults (`defaultValue` for bool, `defaultStringValue`, `defaultNumberValue`, `defaultVersionGateValue`). `RemoteConfigCatalog.all` is now a pure mapping: `FeatureFlag.allCases.map(RemoteConfigKeyDefinition.init(flag:))` — one source of truth, no duplicated declarations.
- `isAppOnly` is now `kind != .bool || <existing auth./kill. prefix check>`: any non-bool flag is automatically app-only, which keeps `AdminHomeView.featuresOn` (`FeatureFlag.allCases.filter { !$0.isAppOnly && session.isOn($0) }`) safe — `session.isOn`/`FlagResolver` is bool-only and must never be called for a non-bool flag. A regression test (`everyNonBoolFlagIsAppOnly`) guards this invariant.
- Added a 4th value kind, `versionGate`, for features gated by app version rather than a flat bool: `VersionGateValue { enabled: Bool, minVersion: String? }`, with `isOn(currentAppVersion:)` reusing the existing `AppVersion` comparator (`ApoorvaModels/Session/SessionPhase.swift`). Scope: app-level only, same as `min_app_version` — no org/store/role layering.
- `RemoteConfigServicing` gained `jsonValue<T: Decodable>(forKey:as:)` and `RemoteConfigDefaultValue` gained `.json(Data)`, so any future object-shaped kind can reuse the same fetch/default/override plumbing (`FirebaseRemoteConfigService`, `NoOpRemoteConfigService`, `DebugRemoteConfigOverrideService`) just by adding a new `RemoteConfigValueKind` case and a Codable value type — not specific to version gates.
- No concrete version-gated `FeatureFlag` case exists yet (nothing named a real feature needing it) — the mechanism is fully built and tested (`VersionGateValueTests`, `RemoteConfigJSONRoundTripTests`, `DebugRemoteConfigOverrideServiceTests.json*`, `DeveloperSettingsViewModelTests.versionGateOverrideRoundTrips`) so adding a real one is a one-line addition to `FeatureFlag`.

## Update 2026-11-13: `AppConfig` is the single typed read path

- `AppConfig` (`ApoorvaServices/RemoteConfig`) wraps the override-aware `RemoteConfigServicing` and is keyed by `FeatureFlag` (`bool(_:)`, `string(_:)`, `minAppVersion`), applying compiled defaults so callers never read raw keys or repeat the fallback.
- One container-owned instance (`AppContainer.appConfig`), injected into `AppSession` (exposed as `session.config`) and `AppCoordinator`; deliberately not a static singleton (repo rule: no singletons).
- Bool flags still go through `session.isOn(_:)`; non-bool flags through `session.config`. `FlagOverridesViewModel` keeps the undecorated service to show remote vs override.

## Update 2026-11-13: fetch logging and launch fetch

- `FirebaseRemoteConfigService.fetchAndActivate` logs (category `config`, info) fetch start, result status + duration, and one line with every catalogue key as `key=value(source)` (source remote/default/static); failures log an error and rethrow. Covers both the launch fetch and Developer "Fetch now". Formatting is in `RemoteConfigLogFormatter` for testability.
- `AppCoordinator` fetches once at launch and recomputes the phase afterwards, so a changed `min_app_version` applies without waiting for another session emission.
- Debug builds create `FirebaseRemoteConfigService(minimumFetchInterval: 0)`; release keeps Firebase's 12h default. Without this, a console change kept returning the cached template (`usingPreFetchedData`) for up to 12 hours.
- The Feature flags screen distinguishes Firebase values from compiled defaults via `RemoteConfigServicing.isRemoteValue(forKey:)` (Firebase `configValue.source == .remote`): rows read `Remote: x` or `Default: x (not in Firebase)`.
- The Feature flags screen only overrides existing flags: the free-text "add flag" field is gone, local rows are one per bool catalogue flag (Default/On/Off), `setFlag`/`setRemoteConfigOverride` ignore unknown keys, and stale invented overrides are pruned on init. New flags are created in `FeatureFlag` and the Firebase console only.

## Update 2026-11-28: dot-namespaced flags grouped into one JSON parameter per namespace

**Problem found:** attempting to create the Firebase console parameters for the `FeatureFlag` catalogue (via `firebase deploy --only remoteconfig`) failed with `400 VALIDATION_ERROR: INVALID_KEY` for `billing.credit_sales` — **Firebase Remote Config parameter keys cannot contain dots**. 25 of 29 `FeatureFlag.rawValue`s are dot-namespaced (`billing.*`, `auth.*`, `plan.*`, `insights.*`, `printing.*`, `inventory.*`, `staff.*`, `offers.*`, `summary.*`, `kill.*`) and could never exist as literal Remote Config parameters as originally coded — the app-level override path for most flags was unreachable.

**Exploration:**
- Firestore (org/store/role/platform flags, `OrgSettings.swift`) has no dot problem — map field keys tolerate dots fine. Only the Remote Config *fetch* layer needed to change; `FlagResolver`, `AppSession`'s Firestore merging, and every `.isOn(...)` call site (`MoreCoordinatorView`, `NewBillCoordinatorView`, `CustomersCoordinatorView`, `MoreMenuView`, `CheckoutViewModel`, `BillsScreens`, `AuthScreens`, `AdminHomeView`) stay untouched.
- The JSON-object plumbing needed already existed, built for the still-unused `versionGate` kind and already generalized: `RemoteConfigServicing.jsonValue<T: Decodable>`, `RemoteConfigDefaultValue.json(Data)`, `DebugRemoteConfigOverrideService.jsonValue` all work for any `Decodable`/`Encodable`, not versionGate-specific. `Dictionary<String, Bool>` is natively `Codable`, so no new value struct was needed.

**Decision:**
- Each dot-prefix namespace shares one Remote Config parameter whose value is a JSON `[String: Bool]` object (e.g. `billing` → `{"credit_sales": true, "returns": true, ...}`), instead of one parameter per flag. No `FeatureFlag.rawValue` was renamed — Firestore-side keys and `FlagResolver` are unaffected.
- `FeatureFlag.remoteConfigGroupKey` / `remoteConfigFieldName` / `remoteConfigParameterKey` (`FeatureFlags.swift`, mirrored on `RemoteConfigKeyDefinition` in `RemoteConfigCatalog.swift`) derive the group/field from the existing rawValue. `RemoteConfigCatalog.all` keeps its 1:1-with-`FeatureFlag` shape (used for display/iteration); only the two places that actually talk to the backed service became group-aware: `AppConfig.bool(_:)` (via a shared `AppConfig.resolveBool` helper) and `FlagOverridesViewModel` (read/override-set/override-clear).
- Overriding one field in Developer Settings necessarily snapshots the whole group (Remote Config overrides replace a key's value wholesale, there's no field-level merge deeper in the stack) — documented as an accepted tradeoff, not fixed, since fixing it would mean changing `DebugRemoteConfigOverrideService`'s generic contract.
- A grouped flag's old flat dotted key (e.g. `billing.hold_bills`) is no longer a valid override storage location; `FlagOverridesViewModel.isKnownRemoteConfigKey` now checks `remoteConfigParameterKey` so such pre-migration entries are pruned on init instead of silently going stale.
- Groups: `billing`, `auth`, `plan`, `insights`, `printing`, `inventory`, `staff`, `offers`, `summary`, `kill` (10 total). Ungrouped (valid keys already, unchanged): `orders`, `suppliers`, `expenses`, `min_app_version`.
- Explicitly out of scope: richer non-bool fields (e.g. a `split_payment_modes: [String]` array) don't fit a uniform `[String: Bool]` value — introduce a dedicated per-group `Codable` struct (like `VersionGateValue`) only when a concrete non-bool field is actually needed.
- Firebase console creation was scoped to `apoorva-debug-8f9eb` only (not `apoorva-4ad68`/`apoorva-production`) per explicit user choice, and is still pending re-deploy with the corrected grouped template — blocked on verifying the code changes build (no iOS Simulator available in this worktree to run `scripts/build.sh`).

## Update 2026-11-28 (later): every bool flag is grouped, not just dot-namespaced ones

**Problem found:** `orders`, `suppliers`, `expenses` (no dot in their rawValue) were left as flat `BOOLEAN` Remote Config parameters by the grouping change above. If one of these ever needed to grow into an object later, that would mean changing an *existing* parameter's `valueType` (bool → JSON) — which Firebase's `boolValue(forKey:)` reads as `false` for any legacy client (it only recognizes tokens like `"true"/"1"/"yes"`, not a JSON string), silently flipping the flag off for every user on an old build until they update. No crash, no forced-update trigger — just a silent regression.

**Decision:**
- `FeatureFlag.remoteConfigGroupKey` / `RemoteConfigKeyDefinition.remoteConfigGroupKey` (`FeatureFlags.swift`, `RemoteConfigCatalog.swift`) now return a catch-all group, `"misc"`, instead of `nil` for a bool flag with no dot namespace. Every bool flag is grouped now — only `min_app_version` (non-bool) stays a flat parameter. No other production code changed: `RemoteConfigCatalogDefaults`, `AppConfig`, `FlagOverridesViewModel` were already generic over "grouped vs flat" from the first grouping change.
- General policy going forward: **never change an existing Remote Config parameter's `valueType`.** Adding a new field to an existing group's JSON object is safe (old clients decoding `[String: Bool]` just ignore unknown keys) — that's the normal way to add a new flag. If a flag ever needs a genuinely different shape (e.g. an array), mint a *new* parameter key for it and let legacy clients keep reading the old key's compiled default; retire the old key later, gated by `min_app_version`, same as any other breaking migration.
- `FlagOverridesViewModel.isKnownRemoteConfigKey` already prunes a flag's stale pre-grouping flat key on init (added in the first grouping change) — this extends unchanged to `orders`/`suppliers`/`expenses`' own keys, which are no longer valid storage locations either.
- Firebase console (`apoorva-debug-8f9eb`): redeployed with 12 parameters — 10 named-namespace JSON groups + the new `misc` JSON group + `min_app_version` (string). Deploying the Remote Config template is a full replace, not a merge, so the old flat `orders`/`suppliers`/`expenses` `BOOLEAN` parameters were removed automatically; confirmed via `firebase remoteconfig:get`.

## Update 2026-11-28 (later still): standalone modules are each their own group, not `misc` or a combined `modules` group

**Request:** keep `orders`/`suppliers`/`expenses` out of the generic `misc` catch-all — each gets its own dedicated group (not one shared group), and each module's value is `{"enabled": true}` rather than a flat bool, so a module can grow a second property later (e.g. a delivery-only setting) without ever changing its field's shape either.

**Correction:** the first pass at this introduced a single combined `modules` group holding all three, plus a `FeatureToggle` value type and a `RemoteConfigGroupFieldValue` generalization to support it — that was a misreading of the request (asked for three *separate* groups, not one shared one) and unnecessary complexity on top of the misreading (`{"enabled": true}` is just a one-key `[String: Bool]` object, no new value type needed). Reverted both; see the actual decision below.

**Decision:**
- `orders`, `suppliers`, `expenses` are each their own one-member Remote Config group, named after themselves, with a single field `"enabled"` (e.g. parameter `orders` → `{"enabled": true}`) — structurally identical to the existing single-member groups (`printing` → `bluetooth`, `kill` → `sync_writes`, etc.), just with the field named `"enabled"` instead of the flag's own name. No new value type: everything stays `[String: Bool]`.
- `FeatureFlag`/`RemoteConfigKeyDefinition.remoteConfigGroupKey` special-case `orders`/`suppliers`/`expenses` → their own `rawValue` (checked before falling through to `"misc"`); `remoteConfigFieldName` special-cases the same three → `"enabled"`. `AppConfig.resolveBool`, `RemoteConfigCatalogDefaults.make()`, `FlagOverridesViewModel` are all unchanged from the first grouping round — no toggle-value branching needed.
- `misc` stays genuinely empty/reserved — nothing maps there today, so no Firebase parameter exists for it.
- **Bug caught and fixed while first extending this (still applies)**: `FlagOverridesViewModel.overrideDisplayValue`'s original (first-grouping-round) implementation marked a sibling field as "Overridden" merely because it was *present* in the stored group blob — but overriding one field always snapshots every sibling into that blob (Remote Config overrides a parameter atomically, there's no partial-object override), so every sibling was always present. Fixed by comparing the stored field value against its live remote/default baseline — "overridden" now means "differs from baseline", not "present in the blob". For `orders`/`suppliers`/`expenses` this is moot in practice (each is a one-member group, no siblings), but the fix is still correct and still in place for `billing`/`auth`/etc.
- Firebase console (`apoorva-debug-8f9eb`): redeployed, 14 parameters — `orders`, `suppliers`, `expenses` each `{"enabled": true}`, replacing the short-lived combined `modules` parameter; confirmed via `firebase remoteconfig:get`.
- **Not yet run**: `scripts/build.sh ApoorvaModels/ApoorvaServices/ApoorvaModules test` — no iOS Simulator in this worktree. All reasoning above is from manual tracing, not a test run; verify before relying on it further.

## Update 2026-11-28: extracted into its own `ApoorvaFeatureFlags` package

**Motivation:** every module that only wanted to read a flag had to `import ApoorvaServices`, which pulls in Firestore/Auth/Analytics/Crashlytics/Performance unconditionally (one monolithic target) — no way to depend on just the flag-reading path. Not a Remote Config logic change: same resolution order, same namespace-grouping scheme, same tests (moved/split, not rewritten).

**What moved:** everything flag-related, catalogue and sync layer alike, into a new local package `libraries/ApoorvaFeatureFlags`:
- From `ApoorvaModels/Access/`: `FeatureFlags.swift` (`FeatureFlag`, `FlagSource`, `FlagResolution`, `FlagResolver`), `RemoteConfigCatalog.swift` (`RemoteConfigKeyDefinition`, `RemoteConfigCatalog.all`, `VersionGateValue`).
- From `ApoorvaServices/RemoteConfig/`: `RemoteConfigServicing.swift`, `AppConfig.swift`, `FirebaseRemoteConfigService.swift`, `NoOpRemoteConfigService.swift`, `FakeRemoteConfigService.swift`, `RemoteConfigCatalogDefaults.swift`, `RemoteConfigLogFormatter.swift`.
- `ApoorvaServices` dropped its `SkipFirebaseRemoteConfig` dependency entirely — nothing in it references Remote Config any more.
- `DebugRemoteConfigOverrideService` stays in `ApoorvaAppCore` (needs `ApoorvaEnvironment`'s `DeveloperToolsProtocol` too), just re-pointed at `ApoorvaFeatureFlags` for the protocol.

**Why the catalogue moved too, not just the sync layer:** `FeatureFlag`/`RemoteConfigCatalog`/`FlagResolver` have no dependency on anything else in `ApoorvaModels`, so nothing stops them moving — except `ApoorvaModels/Org/Vertical.swift`, which read `FeatureFlag.<case>.rawValue` to seed org flag defaults. Since `ApoorvaModels` sits beneath every other package, having it depend on `ApoorvaFeatureFlags` would drag Firebase into the base of the whole module graph (including `ApoorvaOfflineStorage`, which has zero Firebase dependency today). Fixed by changing `Vertical.defaultFlags` and its test (`VerticalTests.defaultFlags`) to raw string literals instead of the `FeatureFlag` enum — `ApoorvaModels`'s `Package.swift` has **zero** dependency on `ApoorvaFeatureFlags`, not even test-only.

**Caught after the first push (crashed Xcode, not just a build error):** an initial version added `ApoorvaFeatureFlags` as a *test-only* dependency of `ApoorvaModelsTests`, so `VerticalTests` could assert against the real `FeatureFlag` cases. Since `ApoorvaFeatureFlags` already depends on `ApoorvaModels` (for `AppVersion`), this made a circular package-manifest dependency — `ApoorvaModels → ApoorvaFeatureFlags → ApoorvaModels` — even though no actual target consumed products in a loop (only the test target used the product). `swift build`/`swift test` would likely have reported this as a clean "cyclic dependency declaration" error, but Xcode's `PluginContextSerializer` (which walks the full package graph to prepare context for the `skipstone` build-tool plugin `ApoorvaModules` uses) has no cycle guard and recurses until it stack-overflows — `EXC_BAD_ACCESS`/`SIGBUS` on `PluginContextSerializer.serialize(package:)`, not a readable error, just a hard Xcode crash on opening the workspace. Lesson: a `.package(path:)` manifest dependency is a cycle risk regardless of which target actually links the product — check the manifest graph, not just which types a file imports.

**Resulting graph:** `ApoorvaFeatureFlags` depends only on `ApoorvaModels` (for `AppVersion`, used by `VersionGateValue.isOn`) + `ManiLogger` + `skip-firebase`'s RemoteConfig/Core products. `ApoorvaModules` and `ApoorvaAppCore` now depend on `ApoorvaServices` (unrelated services) and `ApoorvaFeatureFlags` (flags/config) side by side.

**Not done:** no compatibility re-export from `ApoorvaServices` — every known call site's import was updated directly, since a shim would have let old call sites keep the heavy import without ever adopting the lighter one.

## Update 2026-11-28 (latest): groups become typed, decodable `FeatureFlag` values; `RemoteConfigValueKind` gains `.object`

**Problem found:** `RemoteConfigValueKind` only had `bool`/`string`/`number` — no way to express a real
custom object. Every group (`auth`, `billing`, ...) was an implicit `[String: Bool]` blob, and the
group/field split was *derived at runtime* by slicing `FeatureFlag.rawValue` on its first `.`
(`remoteConfigGroupKey`/`remoteConfigFieldName`). The user asked for: `.object` as a real kind, each
group modeled as one feature flag whose value can be bool/string/number/object, no hardcoded-string
derivation, and each custom object as its own named `Decodable` type.

**Constraint confirmed with the user before implementing** (this file already shows 3 prior reverts
in this exact area from misjudged blast radius — see the 2026-11-28 grouping updates above): org/store/role
must still be able to override one field inside a group, and the ~25 existing
`session.isOn(.creditSales)`-style call sites across `ApoorvaModules`/`ApoorvaAppCore` should not need
to change if an equally-good design exists that avoids it.

**Decision:**
- `FeatureFlag` is now a `struct` (was an enum of 29 leaf cases) — one instance per Remote Config
  parameter: a group (`auth`, `billing`, `printing`, `inventory`, `insights`, `staff`, `offers`,
  `summary`, `plan`, `kill`, `orders`, `suppliers`, `expenses`) or a flat scalar (`minAppVersion`,
  `syncIntervalSec`). It exposes `key` + a computed `value: RemoteConfigValue` (`.bool`/`.string`/
  `.number`/`.objectJSON(Data)`). `isAppOnly` is now a declared fact per flag instead of a runtime
  `rawValue.hasPrefix("auth.")` check.
- New `RemoteConfigGroupValues.swift`: 13 `Codable, Sendable, Equatable` structs, one per group
  (`BillingFlags`, `AuthFlags`, `PrintingFlags`, `InventoryFlags`, `InsightsFlags`, `StaffFlags`,
  `OffersFlags`, `SummaryFlags`, `PlanFlags`, `KillFlags`, `OrdersFlags`, `SuppliersFlags`,
  `ExpensesFlags`), each conforming to `RemoteConfigObjectValue` and declaring its own leaf fields
  exactly once as static `FeatureFlagLeafField` constants + a `leafFields`/`compiledDefault` pair —
  no field name is ever derived by slicing a string at runtime.
- New `FeatureFlagLeaf` struct identifies one bool field inside a group's object. Its static members
  keep the **exact same names** the old per-leaf `FeatureFlag` enum cases used (`.creditSales`,
  `.authGoogle`, `.orders`, ...), so every existing `session.isOn(.creditSales)`/`.access(_:)` call
  site compiles unchanged — Swift infers the new parameter type from context. `AppSession.isOn(_:)`/
  `.resolution(of:)`/`.access(_:)` now take `FeatureFlagLeaf`; `FlagResolver.resolve` is generalized
  to `resolve(leafKey:isAppOnly:compiledDefault:app:org:store:role:)`, same precedence logic as before.
  `AppSession` also gained per-group resolved convenience properties (`billingFlags`, `authFlags`, ...)
  for any call site that wants several fields from one group at once — not required by any existing
  call site, just available.
- `RemoteConfigKeyDefinition` removed entirely (folded into `FeatureFlag` — it existed only because
  the old `FeatureFlag` enum was leaf-grained and something else had to be parameter-grained).
  `RemoteConfigCatalogDefaults.make()` collapsed to a direct map over `FeatureFlag.allCases` — the
  dot-bucketing loop is gone, since groups are now first-class catalogue entries.
- `FlagOverridesViewModel` still shows one Developer Settings row per leaf field (same UX as before),
  now sourced from `flag.objectLeafFields` instead of filtering `RemoteConfigCatalog.all` by a derived
  group key.
- **Explicitly not done:** no Firebase console change — the JSON shape of each group parameter is
  byte-identical to before, and `OrgSettings.Flags`/`Vertical.defaultFlags` in `ApoorvaModels` are
  untouched (leaf storage keys, e.g. `"billing.credit_sales"`, are unchanged).
- **Not yet run:** `scripts/build.sh ApoorvaFeatureFlags test` / `scripts/build.sh ApoorvaModules test`
  — blocked by the auto-mode permission classifier in this session; the user needs to run these
  themselves and report back before this is considered verified.

## Update 2026-11-28 (later): unified into one generic `FeatureFlag<Value>` — `FeatureFlagLeaf`/`FeatureFlagLeafField` removed

**Follow-up correction**, same session as the update above: after seeing the first version (separate
`FeatureFlag` for groups/scalars + `FeatureFlagLeaf`/`FeatureFlagLeafField` for individual bool
fields), the user asked to drop `FeatureFlagLeafField` and make `FeatureFlag` itself generic. Clarified
scope first (per the pattern in `[[project_apoorva_remote_config_grouping]]`/`feedback_confirm_grouping_before_deploying`,
since this repo has a history of reverts here): confirmed the user wants **one** generic type used
uniformly for both a group and an individual leaf, not two cooperating types.

**Decision:**
- `FeatureFlag` is now `FeatureFlag<Value: RemoteConfigFlagValue>` (`RemoteConfigCatalog.swift`). A
  group is `FeatureFlag<BillingFlags>.billing`, a scalar is `FeatureFlag<String>.minAppVersion`, and a
  leaf is `FeatureFlag<Bool>.creditSales` — the *same* struct, specialized differently. A leaf carries
  its own `groupKey`/`jsonFieldName` directly (e.g. `"billing"`/`"credit_sales"`) so it needs nothing
  else to resolve or display itself; these are `nil` for a group or scalar.
- `RemoteConfigFlagValue` (new protocol: `func asRemoteConfigValue() -> RemoteConfigValue`) is what
  `Value` is constrained to — `Bool`/`String`/`Double` conform directly, `RemoteConfigObjectValue` (the
  per-group struct protocol, unchanged otherwise) refines it with a default implementation that
  JSON-encodes `self`. This replaces the old runtime `kind` switch for computing a compiled default.
- `FeatureFlagLeaf`/`FeatureFlagLeafField` are gone. A group's `leafFields` static property now pairs
  a `FeatureFlag<Bool>` directly with its `WritableKeyPath` (`BillingFlags.leafFields: [(field:
  FeatureFlag<Bool>, path: WritableKeyPath<BillingFlags, Bool>)]`) — one less type, one less level of
  indirection; the 29 leaf statics (`FeatureFlag<Bool>.creditSales`, etc.) moved into `FeatureFlags.swift`
  as a `FeatureFlag where Value == Bool` extension, keeping the exact same names so call sites are
  still untouched.
- `AnyFeatureFlag` (new protocol) type-erases `FeatureFlag<Value>` for code that must iterate the whole
  catalogue across different `Value` types (`RemoteConfigCatalog.allGroups: [any AnyFeatureFlag]`).
  Since every leaf is always `FeatureFlag<Bool>` concretely, `RemoteConfigCatalog.allLeaves` stays a
  plain `[FeatureFlag<Bool>]` — no existential needed on that hot path (`AdminHomeView.featuresOn`,
  `AppSession.isOn`).
- `RemoteConfigCatalog.all` (the old 1:1-per-leaf list) is gone; replaced by `.allGroups` (one per
  Remote Config parameter) and `.allLeaves` (derived: `allGroups.flatMap(\.objectLeafFields)`).
- `AppConfig.object<V>(_:)` no longer takes a separate `as: V.Type` — it's inferred from the
  `FeatureFlag<V>` argument directly (`config.object(.billing)` instead of `config.object(.billing, as:
  BillingFlags.self)`).
- Call sites, Firestore (`OrgSettings`/`Vertical.swift`), and the Firebase console parameters are all
  still untouched by this follow-up, same as the update above.
- **Not yet run:** same build/test caveat as above — still blocked by auto-mode permissions in this
  session.

## Update 2026-11-28 (later still): per-field flags removed entirely — a group is just one flag with a config value

**Problem found:** even after unifying into one generic `FeatureFlag<Value>`, the design still
exposed 29 individual dotted-key "leaf" flags (`FeatureFlag<Bool>.creditSales`, carrying
`"billing.credit_sales"`) as first-class public catalogue members, each independently nameable and
overridable. The user pushed back directly: they didn't want per-field flags (dotted or not) treated
as peers of the group flag at all — just **one** flag per group (`billing`), whose value is a
decodable config type (`BillingConfig`).

**Decision:**
- `FeatureFlag<Value>` lost `groupKey`/`jsonFieldName`/`objectLeafFields` — it's back to exactly
  `key`, `title`, `kind`, `isAppOnly`, `defaultValue`. There is no more leaf/field flag type at all;
  `billing` (`FeatureFlag<BillingConfig>`) is the only flag for that whole feature area.
- Every group value struct renamed `*Flags` → `*Config` (`BillingConfig`, `AuthConfig`,
  `PrintingConfig`, `InventoryConfig`, `InsightsConfig`, `StaffConfig`, `OffersConfig`,
  `SummaryConfig`, `PlanConfig`, `KillConfig`, `OrdersConfig`, `SuppliersConfig`, `ExpensesConfig`) —
  matches how the user referred to it ("BillingConfig").
- Per-field org/store/role precedence (`billing.warranty`'s "org can opt in" behavior, etc.) is
  **not** a regression — it still exists, just as a private implementation detail.
  `RemoteConfigObjectValue.overridableFields: [(key: String, path: WritableKeyPath<Self, Bool>)]`
  declares each field's existing Firestore storage key (byte-identical to before) paired with a
  `WritableKeyPath`, used only inside `AppSession.resolvedObject(_:)` — never exposed as a public
  per-field flag, never iterated by anything outside `ApoorvaFeatureFlags`/`AppSession`.
- `AppConfig.bool(_:)` is gone (there's no more bool-valued leaf flag to read). `AppSession.isOn(_:)`/
  `.resolution(of:)`/`.access(_:FeatureFlag)` are gone too (unused in production — confirmed via
  repo-wide grep before removing `.access`). Every production call site that read an individual field
  (`session.isOn(.creditSales)`, ~25 call sites across `MoreCoordinatorView`, `NewBillCoordinatorView`,
  `CustomersCoordinatorView`, `MoreMenuView`, `CheckoutViewModel`, `BillsScreens`, `AuthScreens`,
  `AppCoordinator`) now reads the resolved config's named property instead
  (`session.billingFlags.creditSales`) — the `session.billingFlags`/`.authFlags`/etc. computed
  properties already existed from the prior round, now returning the renamed `*Config` types.
  `AdminHomeView.featuresOn` sums each non-app-only config's `trueFieldCount` (new
  `RemoteConfigObjectValue` extension: `overridableFields.filter { self[keyPath: $0.path] }.count`)
  instead of iterating a per-field catalogue.
- **Developer Settings UX changed**: `FlagOverridesViewModel` now shows exactly one row per catalogue
  flag (`RemoteConfigCatalog.allGroups`, 15 rows) — an object-kind flag's row value is its whole
  config as a JSON blob (edited as raw JSON text, same editing model as the Firebase console itself),
  not one togglable row per field as before. This is a real, intentional UX simplification matching
  "only billing feature flag" applied everywhere, not just an internal refactor — flagged here in
  case the per-field toggle UI is wanted back later (the underlying `overridableFields` data to
  rebuild it still exists, just privately).
- Firestore (`OrgSettings.Flags`, `Vertical.defaultFlags`) and the Firebase console parameters are
  still completely untouched — same keys, same JSON shape, no migration, no redeploy.
- **Not yet run:** same build/test caveat as above — still blocked by auto-mode permissions in this
  session; this is now the third iteration of this exact area in one session without a real compile
  having been run, so verify carefully before trusting any of it further.

## Update 2026-11-28 (final for this session): org/store/role removed — this package is app-level only

**Decision, stated directly by the user:** org/store/role permissioning is a separate concern (a
future permission-matrix feature), not this package's job. `ApoorvaFeatureFlags` now does exactly
one thing: decode an app-level Remote Config value into a typed `Value`, with a compiled fallback.
Also: no speculative type erasure — `FeatureFlag<Value>` lost `compiledValue`/`isAppOnly`, keeping
only `key`/`title`/`kind`/`defaultValue`.

**Removed entirely:**
- `FlagResolver`/`FlagSource`/`FlagResolution` (`Catalog/FeatureFlags.swift`, deleted) — the whole
  org/store/role precedence chain. `AppSession.resolvedObject(_:)` is gone; `session.billingFlags`
  etc. are now one-line `config.object(.billing)` calls, nothing else.
- `AppSession` no longer merges `platform.flags` (Firestore `PlatformConfig`) into feature-flag
  resolution either — Remote Config is now the sole source for this package's flags. `PlatformConfig`
  itself is untouched (still used for plan/trial fields); only its `.flags` dictionary stopped being
  read here.
- `RemoteConfigObjectValue.overridableFields`, `AnyFeatureFlag`, `RemoteConfigFlagValue`,
  `RemoteConfigValue` (the type-erasing enum used only for `compiledValue`/`liveValue`) — all gone.
  Each `*Config` struct is now just properties + `CodingKeys` + `compiledDefault`.
- `FeatureFlag<Value>`'s `groupKey`/`jsonFieldName`/`isAppOnly`/`compiledValue` are gone; it's back to
  `key`/`title`/`kind`/`defaultValue`, with `Value: Sendable` directly (no protocol constraint needed
  now that nothing type-erases it).

**What replaced the removed type-erasure, and why it's a deliberate, explicit tradeoff:**
- `RemoteConfigCatalog.entries: [RemoteConfigCatalog.Entry]` — a plain, non-generic
  `(key, title, kind)` list, hand-written once, used only by `FlagOverridesViewModel` (Developer
  Settings) and `RemoteConfigCatalogDefaults`/`FirebaseRemoteConfigService` logging. It duplicates
  each flag's key/title/kind rather than deriving them from the real `FeatureFlag<Value>` statics —
  accepted on purpose, per the user's explicit "if needed we'll handle it later" rather than
  building a generic/existential catalogue preemptively. Add a line here when adding a new flag.
- `RemoteConfigCatalogDefaults.make()` is now a literal, hand-built dictionary (one line per flag)
  instead of a generic map over a catalogue — same reasoning.
- `RemoteConfigObjectValue.trueFieldCount` (used by `AdminHomeView.featuresOn`) switched from
  iterating a declared field list to `Mirror(reflecting:)`-based counting of `Bool` children — avoids
  reintroducing a per-field list just for this one KPI.
- `FlagOverridesViewModel` reads/writes by `kind` directly against `RemoteConfigServicing` (no
  per-flag typed decode needed for display) — an object-kind flag's live value is read via
  `stringValue(forKey:)` (works for any Remote Config value type, Firebase included). **Bug caught
  while doing this**: the override string must stay in the raw format `RemoteConfigServicing`'s typed
  getters expect (`Bool(string:)`-parseable, i.e. `"true"/"false"`, not `"On"/"Off"`) since
  `DebugRemoteConfigOverrideService.boolValue` parses it that way — an initial pass stored `"On"/"Off"`
  display strings directly, which would have silently broken a future bool-kind top-level flag's
  override (no current flag is bool-kind, so this was latent, not yet user-visible). Fixed by
  comparing/storing the *parsed* value, not the display string — `NoOpRemoteConfigService`/
  `FakeRemoteConfigService.stringValue(forKey:)` were also extended to serve `.json` defaults as
  their raw UTF8 text, matching Firebase's real SDK behavior (`stringValue` works for any type).
- Firestore (`OrgSettings.Flags`, `Vertical.defaultFlags`) is untouched — still written by
  `OrganizationSetupService`/`UITestSeeder` on org creation, just no longer read by this package.
  That data is presumably what the future permission-matrix feature will consume instead.
- **Not yet run:** same build/test caveat as every update above in this session — verify with
  `scripts/build.sh ApoorvaFeatureFlags test` / `ApoorvaModules test` before trusting this further.

## Update 2026-11-28 (last for this session): `FeatureFlag<Value>` constrained to `Decodable`, `RemoteConfigObjectValue` removed

**Problem found:** `AppConfig.object<V: RemoteConfigObjectValue>(_:)` required a bespoke protocol
(`RemoteConfigObjectValue`, with its own `compiledDefault` static) just to decode `Value` — redundant
with `FeatureFlag<Value>.defaultValue`, which already holds the same compiled default per-instance.

**Decision:**
- `FeatureFlag<Value: Decodable & Sendable>` (`Catalog/RemoteConfigCatalog.swift`) — `Value` itself now
  carries the `Decodable` constraint, so any `Decodable` type works as a flag's value with no
  conformance of its own beyond that.
- `RemoteConfigObjectValue` protocol deleted. Every `*Config` struct (`Catalog/RemoteConfigGroupValues.swift`)
  is now plain `Codable, Sendable, Equatable` — `compiledDefault` is just a regular `static let`, not a
  protocol requirement, used only when constructing that flag's catalogue entry
  (`FeatureFlag(key: "billing", ..., defaultValue: .compiledDefault)`).
- `AppConfig.object<V: Decodable>(_:)` decodes via `service.jsonValue(forKey:as:)` (already
  `JSONDecoder`-based) and falls back to `flag.defaultValue` directly — the redundant `V.compiledDefault`
  lookup is gone.
- `trueFieldCount` (previously a `RemoteConfigObjectValue` extension using `Mirror`) moved to a private
  helper in `AdminHomeView.swift` — the only call site — since it has no protocol to hang off any more
  and isn't otherwise part of this package's public surface.
- Scalar flags (`FeatureFlag<String>.minAppVersion`, `FeatureFlag<Double>.syncIntervalSec`) stay on
  `AppConfig.string(_:)`/`.number(_:)` (Firebase's raw string/number getters, not JSON decode) — Firebase
  stores a string parameter's raw text directly (e.g. `1.0.0`), which isn't valid bare JSON, so routing
  scalars through `JSONDecoder` would break reading them. Only object-kind (group) flags decode via JSON.
- **Not yet run:** same build/test caveat as every update above in this session.

## Update 2026-11-29 (later): `FeatureFlagProvider` (renamed from `AppConfig`) owns a resolved-value
cache, raw `get(key:)`, and override persistence directly — `DebugRemoteConfigOverrideService` and
`DeveloperTools.remoteConfigOverrides` removed

**Request:** add `get(key:) -> value` and "array of all feature flags" to the typed config reader, with
overrides persisted — load all flags + compiled defaults up front, then fetch-and-update from remote.
Confirmed scope first (two decisions): replace the existing DEBUG-only override path entirely rather
than add a second one alongside it, and have `get(key:)` return the existing `RemoteConfigDefaultValue`
enum (bool/string/number/json) rather than a new type.

**Decision:**
- `FeatureFlagProvider` (`RemoteConfig/FeatureFlagProvider.swift`) is now `@MainActor` (every call site
  already read it from the main actor — `AppSession`, `AppCoordinator`) and owns two caches: `liveValues`
  (seeded from each catalogue entry's compiled default at init, refreshed wholesale by
  `fetchAndActivate()`) and `overrides` (loaded from an injected `FeatureFlagOverrideStoring` at init,
  pruned of any key no longer in the catalogue the same way `FlagOverridesViewModel` used to prune on
  init).
- New `get(_ key: String) -> RemoteConfigDefaultValue?` (override, else live value; `nil` only for an
  unknown key) and `allFlags: [ResolvedFeatureFlag]` (one entry per catalogue flag: key/title/kind/
  liveValue/isFromRemote/overrideValue). `object(_:)`/`string(_:)`/`number(_:)`/`minAppVersion` are
  unchanged in signature but now read through `get(_:)` too, so they're override-aware without a
  decorator in front of `RemoteConfigServicing`.
- New `setOverride(_ key:value: RemoteConfigDefaultValue?)` / `clearOverrides()` — persisted immediately
  via `FeatureFlagOverrideStoring` (`RemoteConfig/FeatureFlagOverrideStore.swift`, new protocol +
  `UserDefaultsFeatureFlagOverrideStore`, string-prefix-encoded so every value case round-trips through
  one `[String: String]` `UserDefaults` dictionary). Setting a value equal to the current live value
  clears the override instead of storing a redundant one — same behavior as before, now enforced in one
  place instead of in the view model.
- Default `overrideStore` parameter is `InMemoryFeatureFlagOverrideStore` (new, `UITesting/`), not the
  `UserDefaults`-backed one — mirrors how `NoOpAnalyticsService()`/`NoOpCrashReportingService()` are
  already safe zero-config defaults elsewhere in this container. Only `AppContainer.featureFlagProvider`
  passes `UserDefaultsFeatureFlagOverrideStore()` explicitly; every test construction (`FeatureFlagProvider(service:)`
  with no override store) now gets ephemeral, test-isolated overrides for free instead of risking
  `UserDefaults.standard` pollution.
- **Removed entirely:** `DebugRemoteConfigOverrideService` (`ApoorvaAppCore`, + its tests) and
  `DeveloperToolsProtocol.remoteConfigOverrides`/`setRemoteConfigOverride`/`clearRemoteConfigOverrides`
  (`ApoorvaEnvironment`) — `DeveloperTools` keeps only `isOfflineSimulated`/`showsScreenIdentifiers`,
  unrelated toggles that were never part of this override path. `AppContainer.featureFlagProvider` is no
  longer `#if DEBUG`-conditional on which service it wraps; override capability is unconditional, and
  the Developer Settings screen that exposes it to set one stays the actual debug-build gate
  (`makeFlagOverridesViewModel()`, unchanged).
- `FlagOverridesViewModel` (`ApoorvaModules`) now takes a `FeatureFlagProvider` directly instead of
  `RemoteConfigServicing` + `DeveloperToolsProtocol`, building its rows from `allFlags` and parsing
  raw UI text into a `RemoteConfigDefaultValue` before calling `setOverride`. Its public API
  (`remoteConfigRows`, `setRemoteConfigOverride(_:value:)`/`(for:rawValue:)`, `resetRemoteConfigOverrides()`,
  `fetchRemoteConfigNow()`) is unchanged, so `FlagOverridesView` needed no edits at all.
- `RemoteConfigDefaultValue` gained `Equatable` (needed for the "is this override redundant"
  comparison and for tests) — no behavior change for existing conformers.
- One pre-existing behavior change test-writers should expect: `allFlags`/`get(_:)` reflect the remote
  provider's state as of the last `fetchAndActivate()`, not a live pass-through read on every access —
  matches the request's "loads defaults, then fetches and updates" shape. `FlagOverridesViewModelTests`'
  `rowIsOnlyMarkedRemoteWhenFirebaseServesTheKey` was updated to `await` a fetch between marking a key
  remote and asserting on it, since the old version relied on a live, uncached read.
- **Not yet run:** same build/test caveat as every update above in this session — verify with
  `scripts/build.sh ApoorvaFeatureFlags/ApoorvaEnvironment/ApoorvaModules/ApoorvaAppCore test` before
  trusting this further.

## Update 2026-11-29 (later still): the Developer Settings "Feature flags" screen moved from
`ApoorvaModules` into `ApoorvaFeatureFlags`

**Request:** co-locate `FlagOverridesView`/`FlagOverridesViewModel` with the `FeatureFlagProvider` they
read/write, rather than leaving them in `ApoorvaModules`.

**Tradeoff confirmed with the user first:** `ApoorvaFeatureFlags` was deliberately kept lightweight when
it was extracted into its own package (see the "extracted into its own package" update above) —
`ApoorvaModels` + `ManiLogger` + Firebase RemoteConfig only — specifically so a module that only reads a
flag doesn't pull in SwiftUI/Skip/UI-component dependencies. Moving the screen here reverses that for
this package: `ApoorvaFeatureFlags/Package.swift` now also depends on `ManiSwiftUIComponents`, `skip`,
and `skip-fuse-ui` (`SkipFuseUI` product, `import SkipFuse`), and its target gained the `skipstone`
plugin (same reasoning as `ApoorvaModules`: without it, a custom SwiftUI view renders as `EmptyView` on
Android). Accepted explicitly rather than done silently, since it's a real reversal of that prior
decision's stated motivation.

**Decision:**
- `FlagOverridesView.swift` + `FlagOverridesViewModel.swift` moved to
  `ApoorvaFeatureFlags/Sources/ApoorvaFeatureFlags/Developer/` (new folder). Both files dropped their
  now-circular `import ApoorvaFeatureFlags` (they live inside that module now).
  `FlagOverridesViewModelTests.swift` moved the same way to `ApoorvaFeatureFlagsTests/`, now
  `@testable import ApoorvaFeatureFlags` instead of `ApoorvaModules`.
- Only one consumer needed an import added: `ApoorvaAppCore/Router/Views/DeveloperCoordinatorView.swift`
  (`import ApoorvaFeatureFlags` added; it already had `import ApoorvaModules`, which no longer carries
  `FlagOverridesView`). `AppContainer.swift`/`AppCoreCoverageTests.swift` needed no changes — the former
  already imports `ApoorvaFeatureFlags`, the latter only calls `container.makeFlagOverridesViewModel()`
  without naming the return type.
- `ApoorvaModules/Package.swift` is untouched — it still has many other SwiftUI views needing
  `ManiSwiftUIComponents`/`SkipFuseUI`/`skipstone` for unrelated reasons.
- No logic changed in either moved file — same public API, same behavior.
- **Not yet run:** same build/test caveat as every update above — this is a package-manifest change
  (new dependencies + a build-tool plugin on `ApoorvaFeatureFlags`), so re-resolution (`scripts/build.sh
  ApoorvaFeatureFlags build`) is especially worth confirming before trusting this further.

## Update 2026-11-13: local flag override layer removed

- The bool "developer override" layer (`DeveloperTools.flagOverrides`, `FlagResolver` `developerOverride`, `FlagSource.developer`) and the Feature flags screen's "Local overrides" section were removed. The screen only overrides existing catalogue keys, through the Remote Config section (app layer); `setRemoteConfigOverride` ignores unknown keys and invented keys persisted earlier are pruned on init.
- Trade-off: an override changes only the app layer, so an org/store/role "off" can still win; forcing a flag on past those layers is no longer possible.
- New flags are created only in `FeatureFlag` and the Firebase console against the same key.
- Setting an override equal to the current remote/default value clears it instead of storing it, so the "Overridden" badge disappears when a row is set back to its remote value.

## Update 2026-11-28 (continued): per-`Value`-type extensions replaced with a `FeatureFlags` container; keys and defaults no longer hand-duplicated

**Problem found:** each flag was declared as its own `extension FeatureFlag where Value == X { static let x = ... }` — 15 near-identical extension blocks in `Catalog/RemoteConfigCatalog.swift`, one per flag's `Value` type, purely to get `.x` dot-shorthand at call sites. Each declaration also repeated its own string key literal and, for object flags, `defaultValue: .compiledDefault` by hand.

**Decision:**
- `RemoteConfigCatalog.swift` — the 15 extensions are gone. A single `FeatureFlags` enum now holds every flag as an explicitly-typed static constant (`FeatureFlags.billing`, `FeatureFlags.minAppVersion`, ...). Call sites that used the `.x` dot-shorthand (inferred against `FeatureFlag<Value>`) now spell it `FeatureFlags.x`.
- New `RemoteConfigKey: String` enum (`RemoteConfigCatalog.swift`) owns every parameter's literal key once; `FeatureFlags` entries read `RemoteConfigKey.x.rawValue` instead of repeating the string. `FeatureFlag.key` itself stays `String` — `RemoteConfigServicing`, `RemoteConfigCatalogDefaults`, and the rest of the read path are unchanged.
- New `FeatureFlagDefaultValue` protocol (`static var defaultValue: Self { get }`, `RemoteConfigCatalog.swift`) plus a `FeatureFlag` init overload for `Value: FeatureFlagDefaultValue` that fills `defaultValue` from `Value.defaultValue` internally. Every object config (`AuthConfig`, `BillingConfig`, ...) conforms, so `FeatureFlags.billing` no longer passes `defaultValue: .compiledDefault` by hand — just `key:`, `title:`, `kind:`.
  - Named `FeatureFlagDefaultValue`, not `RemoteConfigDefaultValue` — that name was already taken by the unrelated raw bool/string/number/json enum in `RemoteConfig/RemoteConfigServicing.swift` used by `setDefaults(_:)`; reusing it would have been a duplicate-symbol compile error.
  - The two scalar flags (`minAppVersion: String`, `syncIntervalSec: Double`) deliberately do **not** conform and keep passing `defaultValue:` explicitly — their defaults ("1.0.0", 30) are flag-specific, not type-specific, so a shared `String.defaultValue`/`Double.defaultValue` would silently break if a second scalar flag of the same type were ever added.
  - Each object config's `compiledDefault` static was renamed to `defaultValue` (the protocol's requirement name) across `Catalog/*.swift` and the test suite.
- `Catalog/RemoteConfigGroupValues.swift` (the 13-struct file) deleted; each `*Config` struct now lives in its own file under `Catalog/Configs/` (`Configs/AuthConfig.swift`, `Configs/BillingConfig.swift`, etc.), separate from `RemoteConfigCatalog.swift`.
- `Catalog/RemoteConfigCatalog.swift` itself was a jumbo file holding `RemoteConfigValueKind`, `FeatureFlag`, `FeatureFlagDefaultValue`, `RemoteConfigKey`, and `FeatureFlags` together — split into one file per type (`RemoteConfigValueKind.swift`, `FeatureFlag.swift`, `FeatureFlagDefaultValue.swift`, `RemoteConfigKey.swift`, `FeatureFlags.swift`), leaving `RemoteConfigCatalog.swift` with just its own `entries` list.

## Update 2026-11-28 (continued further): `RemoteConfigCatalog.entries` derived from `FeatureFlags` instead of hand-duplicated

**Problem found:** `RemoteConfigCatalog.entries` was a second, hand-written `(key, title, kind)` list parallel to `FeatureFlags` — the earlier "accepted on purpose... if needed we'll handle it later" tradeoff (see the "extracted into its own `ApoorvaFeatureFlags` package" update above). Asked to revisit now.

**Decision:**
- New `AnyFeatureFlag` protocol (`Catalog/AnyFeatureFlag.swift`): exposes just `key`/`title`/`kind` — the three fields that don't vary by a flag's `Value` type. `FeatureFlag<Value>` conforms for free (`extension FeatureFlag: AnyFeatureFlag {}`) since it already stores those as plain, non-generic properties; only `defaultValue: Value` is excluded, so no type erasure of `Value` itself is needed.
- `RemoteConfigCatalog.entries` is now `[AnyFeatureFlag] = [FeatureFlags.auth, FeatureFlags.billing, ...]` — the real `FeatureFlags` statics, not a parallel hand-written list. `RemoteConfigCatalog.Entry` struct removed.
- Call sites unaffected beyond type annotations: `FirebaseRemoteConfigService.resolvedEntries()` only ever read `.key`/`.kind` off each entry (duck-typed), so it needed no change. `FlagOverridesViewModel.swift` had three private helpers typed `_ entry: RemoteConfigCatalog.Entry` — retyped to `AnyFeatureFlag`, no logic change.
- **Not yet run:** same build/test caveat as the updates above.

## Update 2026-11-28 (continued further still): `RemoteConfig*` type names in `Catalog/` renamed to `FeatureFlag*`

**Problem found:** four types in `Catalog/` still carried a `RemoteConfig` prefix (`RemoteConfigValueKind`, `RemoteConfigKey`, `RemoteConfigCatalog`, `RemoteConfigCatalogDefaults`) even though everything else in this area had converged on `FeatureFlag*` naming (`FeatureFlag`, `FeatureFlags`, `FeatureFlagDefaultValue`, `AnyFeatureFlag`).

**Decision:** renamed, file and type together:
- `RemoteConfigValueKind` → `FeatureFlagValueKind`
- `RemoteConfigKey` → `FeatureFlagKey`
- `RemoteConfigCatalog` → `FeatureFlagCatalog`
- `RemoteConfigCatalogDefaults` → `FeatureFlagCatalogDefaults`
- Matching test files renamed too: `RemoteConfigCatalogTests.swift` → `FeatureFlagCatalogTests.swift`, `RemoteConfigCatalogDefaultsTests.swift` → `FeatureFlagCatalogDefaultsTests.swift`.
- Every call site updated across both packages: `FeatureFlag.swift`, `FeatureFlagDefaultValue.swift`, `AnyFeatureFlag.swift`, `FeatureFlags.swift` (this package); `FirebaseRemoteConfigService.swift` (this package, `resolvedEntries()`); `ServicesContainer.swift` (`ApoorvaAppCore`, `setDefaults(...)`); `FlagOverridesViewModel.swift` (`ApoorvaModules`).
- Left alone on purpose: `RemoteConfigServicing`, `RemoteConfigDefaultValue` (the raw bool/string/number/json enum), `FirebaseRemoteConfigService`, `NoOpRemoteConfigService`, `FakeRemoteConfigService`, `RemoteConfigLogFormatter`, `AppConfig` — these live in `RemoteConfig/`, not `Catalog/`, and weren't part of this rename's scope. `RemoteConfigCoverageTests.swift` and `FirebaseRemoteConfigServiceTests.swift` keep their names for the same reason — they test those untouched types, not the renamed ones; only the specific calls inside them (`FeatureFlagCatalog.entries`, `FeatureFlagCatalogDefaults.make()`) were updated.

## Update 2026-11-29: `FeatureFlagCatalogDefaults` removed; each flag now carries its own `remoteConfigDefaultValue`

**Problem found:** `FeatureFlagCatalogDefaults.make()` hand-duplicated one line per flag (`FeatureFlags.auth.key: .json(encoded(AuthConfig.defaultValue))`, ...) purely to re-derive, from the outside, a `RemoteConfigDefaultValue` that each flag's own `defaultValue` already determines unambiguously at its declaration site in `FeatureFlags.swift`.

**Decision:**
- `FeatureFlag<Value>` (`Catalog/FeatureFlag.swift`) gained a stored `remoteConfigDefaultValue: RemoteConfigDefaultValue`, computed where `Value`'s concrete type is known instead of via a later generic pass:
  - The `Value: FeatureFlagDefaultValue` init overload (`FeatureFlagDefaultValue.swift`, used by all 13 object configs) now also fills it with `.json(encoded(Value.defaultValue))`. `FeatureFlagDefaultValue` was extended to refine `Encodable` so this encode is possible — every conformer (`AuthConfig`, `BillingConfig`, ...) was already `Codable`, so no config type needed changes.
  - Two new `Value == String` / `Value == Double` initializer overloads (`FeatureFlag.swift`) fill it with `.string`/`.number` respectively, from the same `defaultValue` the scalar flags already pass explicitly — `FeatureFlags.swift`'s `minAppVersion`/`syncIntervalSec` declarations needed no changes at all.
- `AnyFeatureFlag` (`Catalog/AnyFeatureFlag.swift`) gained `remoteConfigDefaultValue` alongside `key`/`title`/`kind` — automatic conformance, same as the other three.
- `FeatureFlagCatalog` (`Catalog/FeatureFlagCatalog.swift`) gained `remoteConfigDefaults()`, a one-line `Dictionary(uniqueKeysWithValues: entries.map { ($0.key, $0.remoteConfigDefaultValue) })` — `FeatureFlagCatalogDefaults.swift` deleted entirely; call sites (`ServicesContainer.swift` ×2) updated.
- `FeatureFlagCatalogDefaultsTests.swift` deleted; its 3 assertions folded into `FeatureFlagCatalogTests.swift` against `FeatureFlagCatalog.remoteConfigDefaults()`. `RemoteConfigCoverageTests.swift`'s `catalogDefaultsCoverEveryKind` updated to the same call.
- **Not yet run:** no iOS simulator runtime is installed on this machine (`xcrun simctl list devices available` returns none), so `scripts/build.sh ApoorvaFeatureFlags test` couldn't be verified locally.
- **Not yet run:** same build/test caveat as the updates above.

## Update 2026-11-30: `FeatureFlagProvider` renamed to `FeatureFlagManager`

**Decision:** renamed, file and type together: `RemoteConfig/FeatureFlagProvider.swift` → `RemoteConfig/FeatureFlagManager.swift`, `FeatureFlagProviderTests.swift` → `FeatureFlagManagerTests.swift`. The `featureFlagProvider` property/parameter name was renamed to `featureFlagManager` everywhere for consistency with the type. Call sites updated: `AppContainer.swift`, `AppCoordinator.swift`, `FlagOverridesViewModel.swift` (`ApoorvaFeatureFlags`); `AppSession.swift` (`ApoorvaModules`); test files in both packages and `ApoorvaAppCore`.
- **Not yet run:** same build/test caveat as the updates above.

## Update 2026-11-30 (later): new `FeatureFlagProvider` — the package's public read-only facade

**Problem found:** every external reader of a flag (`AppSession.authFlags`, `.billingFlags`, ...) called `FeatureFlagManager.object(FeatureFlags.auth)` directly, so anything outside `ApoorvaFeatureFlags` depended on the manager's full surface (overrides, `allFlags`, `fetchAndActivate`) just to read one typed config.

**Decision:**
- New `RemoteConfig/FeatureFlagProvider.swift`: a `@MainActor` class wrapping a `FeatureFlagManager`, exposing one named property per catalogue flag — `authConfig`, `billingConfig`, `printingConfig`, `inventoryConfig`, `insightsConfig`, `staffConfig`, `offersConfig`, `summaryConfig`, `planConfig`, `killConfig`, `ordersConfig`, `suppliersConfig`, `expensesConfig` (each `manager.object(FeatureFlags.x)`), plus `minAppVersion` and `syncIntervalSec`. No override/fetch/`allFlags` surface — that stays manager-only.
- `AppContainer` gained `featureFlagProvider` (lazy, built from `featureFlagManager`) alongside the existing `featureFlagManager`. `AppSession`'s `config` property and init parameter changed type from `FeatureFlagManager` to `FeatureFlagProvider`; its existing `authFlags`/`billingFlags`/etc. computed properties were left in place (so the ~10 call-site files across `ApoorvaModules`/`ApoorvaAppCore` that read `session.authFlags` etc. needed no change) but now delegate to `config.authConfig` etc. instead of `config.object(_:)`.
- `AppCoordinator`'s two scalar reads (`minAppVersion`, the sync-interval base delay) switched to `appContainer.featureFlagProvider`; `fetchAndActivate()` stayed on `appContainer.featureFlagManager` since that's a management/lifecycle call, not a flag read.
- `FlagOverridesViewModel`/Developer Settings unchanged — still takes `FeatureFlagManager` directly via `AppContainer.makeFlagOverridesViewModel()`.
- New `FeatureFlagProviderTests.swift` (`ApoorvaFeatureFlags`) covers: default fallback, reading a live/overridden remote value through to the typed property.
- **Not yet run:** same build/test caveat as the updates above.

## Update 2026-11-30 (later still): `FeatureFlagProvider` is now the only public type this package exposes

**Problem found:** asked to lock down the package's public surface to just `FeatureFlagProvider` (plus the `*Config` model structs it returns, which have to stay public since they're part of its signature) — everything else (`FeatureFlagManager`, the raw `FeatureFlag<Value>`/`FeatureFlags`/`FeatureFlagKey`/`FeatureFlagValueKind`/`FeatureFlagValue`/`AnyFeatureFlag`/`FeatureFlagDefaultValue`/`FeatureFlagCatalog`, every `RemoteConfigServicing` conformer, both override-store types, `FlagOverridesView`/`FlagOverridesViewModel`/`RemoteConfigRowDisplay`/`RemoteConfigFieldDisplay`/`ResolvedFeatureFlag`) should become internal.

**Decision:**
- Dropped `public` from every one of those declarations (type + every member — Swift requires it per-declaration, not just on the type).
- This broke three things that used to reach past `FeatureFlagManager`/`FlagOverridesView` directly from other packages, so `FeatureFlagProvider` grew the surface to cover them instead:
  - **Wiring the real service:** `ServicesContainer.remoteConfigService` (the Fake-vs-Firebase, `minimumFetchInterval` branching) moved verbatim into a new `FeatureFlagProvider.live(isUITesting:)` static factory. It takes `isUITesting` as a parameter rather than reading `UITestingConfig` itself, since `UITestingConfig` lives in `ApoorvaAppCore`, above `ApoorvaFeatureFlags` in the dependency graph — this package can't see it. `AppContainer.featureFlagManager` was deleted; `AppContainer.featureFlagProvider` now reads `FeatureFlagProvider.live(isUITesting: UITestingConfig.isEnabled)`. `ServicesContainer.remoteConfigService` deleted outright (nothing else used it).
  - **Developer Settings:** new `FeatureFlagProvider.makeOverridesView(onChange:) -> AnyView` builds `FlagOverridesViewModel`/`FlagOverridesView` internally and hands back an opaque view. `AppContainer.makeFlagOverridesViewModel() -> FlagOverridesViewModel?` became `makeFlagOverridesView() -> AnyView?` (same `#if DEBUG` gate as its siblings); `DeveloperCoordinatorView`'s `.flags` case renders that view directly instead of wrapping its own `FlagOverridesView(viewModel:)`.
  - **Cross-package test/preview seeding:** tests in `ApoorvaModules` (`AppSessionTests`, `CashflowAndReceiptViewModelTests`) and `AppSession`'s own default parameter previously built `FeatureFlagProvider(manager: FeatureFlagManager(service: NoOpRemoteConfigService()))` by hand — no longer possible once those types are internal. New `FeatureFlagProvider.test(auth:billing:...:minAppVersion:syncIntervalSec:)` static factory takes one optional typed config per flag (each defaulting to `.defaultValue`) plus the two scalars, builds a `NoOpRemoteConfigService` and seeds it by JSON-encoding whichever configs were passed. `AppSession`'s `featureFlagProvider` default became `.test()`; the one test that needed a non-default flag (`remoteConfigDrivesAppLayer`) now passes `.test(orders: orders)` with a mutated copy of `OrdersConfig.defaultValue`, instead of hand-encoding raw JSON against a raw key string.
- `FeatureFlagProvider.init(manager:)` itself is `internal` now (only `live`/`test` construct one from outside the package); `FeatureFlagManagerTests`/`FeatureFlagProviderTests`/`FlagOverridesViewModelTests`/`RemoteConfigCoverageTests` inside `ApoorvaFeatureFlagsTests` are unaffected since they already use `@testable import`.
- New tests added to `FeatureFlagProviderTests.swift`: `test(...)`'s default-fallback and selective-seeding behavior, `live(isUITesting: true)`, `fetchAndActivate()` delegating, `makeOverridesView` not crashing.
- **Not yet run:** same build/test caveat as the updates above — this one is a wider access-control change than the others, so building `ApoorvaFeatureFlags`, `ApoorvaAppCore`, and `ApoorvaModules` before merging matters more than usual.

## Update 2026-12-10: new `notifications` object flag gates the notifications UI

- New `.object` flag `notifications` (`NotificationsConfig`, one bool `enabled`, default `false`), wired through `FeatureFlagKey`, `FeatureFlags`, `FeatureFlagCatalog`, `FeatureFlagProvider.test(notifications:)` / `notificationsConfig`, and `AppSession.notificationsFlags`.
- Gates: the Home bell button (`HomeView.header`) is hidden when disabled, and `HomeCoordinatorView.handle(.notifications)` no longer presents the route. No Settings/More "Notifications" row exists, so none was gated.
- Console (`apoorva-debug-8f9eb`): `notifications` JSON parameter created as `{"enabled": true}` by redeploying the full template (14 existing parameters carried over unchanged); confirmed via `firebase remoteconfig:get`. Production projects (`apoorva-4ad68`, `apoorva-production`) not touched, so the compiled default (`false`) applies there. Adding fields later is safe per the valueType policy above.
- Verified manually on a debug build: enabling shows the Home bell, disabling hides it.
- **Not yet run:** `scripts/build.sh ApoorvaFeatureFlags test` failed on the missing iPhone 17 simulator (no code failure), so unit tests have not run.

## Update 2026-12-11: eight Settings-row object flags (default off)

- `admin` `.object` flag `{"enabled": true}` (`AdminConfig`, `AppSession.adminFlags`) gates the Admin row in More (`MoreMenuView`); defaults on so existing owners keep access.
- New `.object` flags, each `{"enabled": false}`: `signed_in_devices`, `language`, `sign_in_methods`, `receipts`, `tax`, `payments`, `backup`, `in_app_purchases` (`*Config` structs, wired like `notifications`, plus `AppSession.*Flags`).
- Gates (`SettingsHubView`): Devices, Language, Sign-in methods, Receipts, Tax, Payments, Backup & data rows; `in_app_purchases` gates the Plan row (upgrade entry point). Deep routes (e.g. `HomeCoordinatorView` upgrade → `.settings(.plan)`) are not gated.
- Console (`apoorva-debug-8f9eb`): full template redeployed, 23 parameters, all eight `{"enabled": false}`; verified via `firebase remoteconfig:get`. Production projects untouched.
- **Not yet built/tested.**

## Follow-up: billing `create` / `edit` properties
- Added `create` and `edit` (default on) to `BillingConfig`. `create` gates New Bill: the FAB (`HomeTabsCoordinatorView`), a guard in `HomeTabsCoordinator.newBillTapped/startBill` (covers Home buttons), and the customer-detail "New bill" button. `edit` hides "Edit bill" in the `BillDetailView` menu.
- Return/exchange opens through `newBillTapped`, so it is also blocked when `create` is off. Not yet built/tested; the Remote Config console parameter still needs the two keys.
- Console (`apoorva-debug-8f9eb`): `billing` redeployed with `create`/`edit` (full-template replace; other 22 parameters unchanged).
- `customer` `.object` flag `{"enabled": true}` (`CustomerConfig`, `AppSession.customerFlags`) added; gates the Customers tab in `HomeTabsCoordinatorView` (other customer entry points, e.g. pickers in billing, are not gated). Console (`apoorva-debug-8f9eb`): `customer` created via full-template deploy (25 parameters, others unchanged), verified with `firebase remoteconfig:get`.
- `cashflow` / `invitations` / `help` / `design` `.object` flags `{"enabled": true}` (`*Config`, `AppSession.*Flags`). Gates: `cashflow` → More Cashflow chip + Home Cash entry/Day close chips (`MoreMenuView`, `HomeView`); `invitations` → More Invitations row; `help` → More Help row; `design` → Appearance row in More and `SettingsHubView`. Cashflow deep routes/Daily summary screens themselves are not gated. Console (`apoorva-debug-8f9eb`): all four created via full-template deploy (29 parameters, others unchanged).
- Billing `create`/`edit` audit: every New Bill entry already ran through `newBillTapped`/`startBill` (guarded), but several buttons stayed visible and did nothing when `create` was off. They are now hidden: first-run "Create first bill" and the "bill" step, Home trending-designs/catalog tiles (jewellery), the Held bills More chip, bill-detail "Return / exchange", and order-detail "Deliver". `edit`: the `.billEdit` route now shows "Editing bills is turned off" when off, and `ReceiptView` takes `canEdit` (its Edit button never showed after checkout anyway).
- Offers is its own More segment ("Offers", `MoreMenuView.offerItems`), no longer under Customers (the Customers screen's "Wishes & offers" menu button and its `onOffers` parameter were removed). Gated by the `offers` group's new `enabled` flag (default true) plus `messages` (`OffersConfig`); console (`apoorva-debug-8f9eb`) `offers` parameter updated to `{"enabled": true, "messages": true}` via full-template deploy (29 parameters, others unchanged), verified with `firebase remoteconfig:get`; production untouched; a `customer.offers` key was tried and reverted.
- Added `scan_barcode` and `quick_item` (default on) to `BillingConfig`, passed via `POSConfig.allowsScan/allowsQuickItem` (`NewBillCoordinatorView.config`). They hide the New Bill More-menu items and the "Quick item" empty-state action (`POSView`, `QuickGridPOSView`, `FindItemsSheet`). Also removed "Bill discount" from the More menu (sheet/action left in place; iOS UI tests `POSUITests` that open it via the menu need updating).
