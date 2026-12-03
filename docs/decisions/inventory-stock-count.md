# Initial-stock onboarding + periodic stock count

**Date:** 2026-12-03
**Context:** User asked for 5 inventory capabilities: (1) sale decrements stock, (2) a stock-count/verification screen flagging mismanagement, (3) a purchases screen incrementing stock + vendor together, (4) initial stock entry for established shops, (5) a periodic checklist-style reconciliation with mismatch calc, adjust, and final report.

## Exploration
- (1) sale → stock decrement is already implemented: `SaleLifecycleRepository.recordEffects`/`moveStock` (`libraries/ApoorvaRepository/Sources/ApoorvaRepository/SaleLifecycleRepository.swift`) decrements `InventoryItem.currentStock` and writes a `StockMovement` on every confirmed sale (and reverses it on cancel/edit).
- (3) purchases + vendor + stock increment are already implemented: `StockRepository.recordPurchase` (`libraries/ApoorvaRepository/Sources/ApoorvaRepository/StockMoneyPeopleRepositories.swift:143-180`), `Purchase`/`PurchaseLine`/`Supplier` models, `SupplierScreens.swift`/`SupplierViewModels.swift`, wired into `MoreRoute`/`MoreCoordinatorView`, gated by `FeatureFlags.suppliers`.
- The append-only `StockMovement` ledger (`libraries/ApoorvaModels/Sources/ApoorvaModels/Org/StockMovement.swift`) and the per-item adjust primitive `StockRepositoryProtocol.adjust(itemId:_:reason:note:by:)` already exist and are the right thing to reuse for (2)/(5) rather than inventing a new write path.
- `StockMovementReason.opening` is defined but dead — no code ever constructs it.
- Onboarding (`libraries/ApoorvaModules/Sources/ApoorvaModules/Onboarding/OpeningBalances.swift`, step 4/4) captures customer/supplier dues and cash-in-drawer, but never touches inventory — confirmed via grep, zero references. It's a *soft* step (reached by chaining or the Home first-run checklist), never a hard `SessionPhase` gate.
- Every non-`InventoryItem` collection (`Purchase`, `Expense`, `DayClose`, etc.) rides the generic `OrgDocument` + `OrgCollectionRepository` path (`RepositoryContainer.makeOrgCollectionRepository`) — no bespoke SkipSQL files needed for a new collection; `InventoryItem`'s own per-type SkipSQL files are legacy, not the pattern to copy.

## Decision
Ship (2)+(5) and (4) as **two separate features** (user explicitly declined merging them):
- **Feature A** — new onboarding step "Initial Stock" (soft, chained after Opening Balances, step indicator 5/5), offering Bulk (reuse `ItemImportView` as-is) / Manual (reuse `ItemFormView` per item) / Skip. No new `StockMovement` write path — new-item creation already sets `currentStock` directly with no movement row (correct: no prior state to delta against). `StockMovementReason.opening` stays unused.
- **Feature B** — new "Stock Count" screen off the Inventory toolbar: new `StockCountSession`/`StockCountLine`/`StockCountScope` models (`ApoorvaModels/Org/StockCountSession.swift`, embedding lines like `Purchase` embeds `PurchaseLine`, riding the generic `OrgDocument` path); `StockRepositoryProtocol.applyStockCount(_:by:)` extension that loops variant lines through the existing `adjust(..., reason: .adjustment, note: "Stock count #N")` call, then locks the session. One shared `@Observable` view model drives two switchable count-entry UIs (fast inline list vs. one-at-a-time keypad reusing `StockAdjustView`'s hero+keypad) without losing entered data when switching; scope supports both "all items" and category/search-filtered sessions. Gated by the existing `session.can(.editInventory) && session.inventoryFlags.edit` — no new permission or feature flag.
- Full plan: `/Users/manikantanandam/.claude/plans/have-implemented-when-soft-scott.md`.

## Why
- Reuses the existing append-only movement ledger and `adjust()` primitive instead of a parallel write path — keeps the audit-immutability invariant (docs FR-03/NFR-04/26) intact with no new risk surface.
- Extending `StockRepositoryProtocol` rather than adding a new actor: the only new logic is "call existing adjust per line, then persist" — already that actor's responsibility.
- `StockCountSession` follows the generic `OrgDocument` pattern (not `InventoryItem`'s bespoke SkipSQL) because every other Org collection already does, and it needs zero new storage plumbing.
- Deferred/rejected: unifying initial-stock entry into the first stock-count session (simpler, one less screen) — user explicitly wanted them separate; a new design-system stepper component for the list-mode count entry — deferred in favor of reusing `ManiInputField(keyboard: .numberPad)` to avoid scope creep.

## Follow-up: dedicated menu entry for Initial Stock
Feature A (Initial Stock) was originally reachable only via the Home first-run checklist — no way back in if a shop skipped it or needs to re-run it later. Added a permanent "Set initial stock" item to the Inventory `⋯` menu (`InventoryView.swift`'s `InventoryMenu` enum, gated by the same `canCount`/`editInventory` check as Stock count), routed via a new `InventoryRoute.initialStock` case through `MoreCoordinatorView`/`MoreRoute`, reusing the same `InitialStockView`/`makeInitialStockViewModel()` the onboarding flow uses — no duplicate screen.
