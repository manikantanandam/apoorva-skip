---
name: Feature
about: A user-facing feature or requirement (FR-xx)
labels: ''
---

## Requirement
<!-- FR-xx from docs/02-requirements.md. Parent issue: #nn -->

## Acceptance criteria
- [ ]

## Modules touched
<!-- ApoorvaModels / OfflineStorage / Services / Repository / Modules / AppCore / FeatureFlags -->

## Functional checklist
<!-- Tick or write "N/A: reason". Do not delete lines. -->
- [ ] Entry point / navigation (route, coordinator, role who sees it)
- [ ] Screen + view model, empty / loading / error states
- [ ] Validation and edge cases
- [ ] Persistence: local SQLite first, then Firestore sync (offline-first)
- [ ] Session / state refresh after the change (`AppSession`)
- [ ] Wiring in `AppContainer` / `ModulesContainer`

## Non-functional checklist
- [ ] **Analytics (GA4):** `screen_view` + feature events (flat params, no PII) via `AnalyticsServicing`; update `docs/decisions/analytics.md`
- [ ] **Crashlytics non-fatals:** `recordNonFatal(_:context:)` for unexpected failures, breadcrumbs via `log(_:)`, no PII
- [ ] **Performance:** trace for slow or critical paths (`PerformanceMonitoringServicing`)
- [ ] **Logging:** `AppLogger`, no `print()`, no PII
- [ ] **Security / multi-tenancy:** Firestore rules, roles, tenant scoping (`docs/08`, `docs/09`)
- [ ] **Offline and sync:** conflict policy, behaviour with no network (`docs/decisions/sync.md`)
- [ ] **Feature flag / Remote Config:** gated or not, and why (`docs/05`)
- [ ] **Localization and formatting:** strings in catalogs, locale-independent dates/numbers (NFR-09)
- [ ] **Accessibility and UI:** Mani components, identifiers, Dynamic Type, iOS + Android
- [ ] **Concurrency:** Swift 6 strict (`@MainActor`, `Sendable`)
- [ ] **Data model / migration:** SQLite schema, Firestore model (`docs/12`)

## Testing checklist
- [ ] Unit tests (view model, service, repository)
- [ ] Analytics + non-fatal assertions via spies
- [ ] iOS UI test + Android Maestro twin (`scripts/check-ui-test-parity.sh`)

## Docs checklist
- [ ] `docs/02` requirement status
- [ ] Relevant numbered docs (`docs/01`–`12`)
- [ ] Entry in `docs/decisions/` (update the topic file in place)

## Open questions
