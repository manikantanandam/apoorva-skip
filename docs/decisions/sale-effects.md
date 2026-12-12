# Sale effects (stock + customer dues) — issue #12

**Where:** `SaleLifecycleRepository.recordEffects`, called from `CheckoutViewModel.confirmSale` after `confirmSale`.

**Decisions**
- A credit sale with no customer phone is rejected up front (`SaleLifecycleError.creditNeedsCustomer`) before any write, so stock never moves without its due.
- An item id missing from inventory gets no `StockMovement` (previously a movement was saved with no stock change). It is logged as a warning, `recordEffects` returns the skipped ids, and `CheckoutViewModel.effectsWarning` tells the user so the item can be checked.
- A `recordEffects` failure no longer vanishes (`try?`): it is logged and surfaced as `CheckoutViewModel.effectsWarning`. The confirmed sale is kept.
- Stock and ledger writes are still not atomic (separate collections); retry/compensation is not built. Open follow-up.

**Still open:** UI test + Maestro twin for a credit sale; showing `effectsWarning` on the post-checkout screen.
