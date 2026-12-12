# 12 — Firestore Data Model (as-is snapshot)

Baseline of the **live** Firestore structure as read by this app. Derived from code (`libraries/ApoorvaModels`, `libraries/ApoorvaServices`), not from the live database. Items marked **⚠ verify** must be confirmed against live data (read-only, Firebase console).

## Schema versions

The tables below document **every** version at once. Anything not listed in the changelog exists since v1. To ship a new version, add a row to the versions table and list what it adds or removes in the changelog (collections by path, fields as `Model.field`); the site's version dropdown and compare view read these two tables.

| Version | Name | Source | Notes |
|---|---|---|---|
| v1 | Production | Legacy Dart/Flutter app | Live production data. Everything else must stay readable against it |
| v2 | Apoorva Skip | This app (Swift + Skip) | Additive only on top of v1: new collections and optional fields |

### Changelog

| Version | Change | Target | Notes |
|---|---|---|---|
| v2 | add | `organizations/{orgId}/heldBills/{id}`, `organizations/{orgId}/customerLedger/{id}`, `organizations/{orgId}/stockMovements/{id}`, `organizations/{orgId}/auditEvents/{id}` | Hold-bill drafts, dues ledger, stock deltas, audit trail |
| v2 | add | `organizations/{orgId}/settings/org`, `organizations/{orgId}/stores/{id}`, `organizations/{orgId}/members/{uid}`, `organizations/{orgId}/suppliers/{id}`, `organizations/{orgId}/categories/{id}` | Org setup, stores, suppliers (`members` is documented but not used) |
| v2 | add | `organizations/{orgId}/servicePackages/{id}`, `organizations/{orgId}/customerPackages/{id}`, `organizations/{orgId}/orders/{id}`, `organizations/{orgId}/warrantyClaims/{id}` | Parlour packages, orders, warranty |
| v2 | add | `organizations/{orgId}/purchases/{id}`, `organizations/{orgId}/supplierLedger/{id}`, `organizations/{orgId}/expenses/{id}`, `organizations/{orgId}/dayCloses/{dd-MM-yyyy}`, `organizations/{orgId}/attendance/{dd-MM-yyyy_memberId}`, `organizations/{orgId}/salaryPayments/{id}` | Purchasing, expenses, day close, staff |
| v2 | add | `invites/{orgId}_{email}`, `platform/config` | Top-level invites and platform config |
| v2 | add | `Sale.cancelReason`, `Sale.cancelledAt`, `Sale.cancelledBy`, `Sale.editReason`, `Sale.editedAt`, `Sale.storeId`, `Sale.billNumber`, `Sale.returnOfSaleId`, `Sale.serverUpdatedAt` | Cancel, edit and return bills. Optional |
| v2 | add | `InventoryItem.barcode`, `InventoryItem.sellPrice`, `InventoryItem.costPrice`, `InventoryItem.wholesalePrice`, `InventoryItem.categoryId`, `InventoryItem.unit`, `InventoryItem.lowStockThreshold`, `InventoryItem.imageURLs`, `InventoryItem.designCode`, `InventoryItem.variantsJSON`, `InventoryItem.warrantyMonths` | Optional |
| v2 | add | `Customer.creditLimit`, `Customer.birthday`, `Customer.priceTier`, `Customer.notes`, `Customer.whatsappReceipts` | Optional |
| v2 | add | `SaleItem.doneByStaffId`, `SaleItem.doneByName`, `SaleItem.warrantyMonths`, `SaleItem.variant`, `SaleItem.weight`, `SaleItem.unit` | Optional, additive line fields |

## 1. Overview

- Tenancy is by **path**: everything lives under `organizations/{orgId}`. No `orgId`/`shopId` field on documents.
- Auth: Firebase Auth email + password only (`AuthService.swift:32`).
- The selected org comes from `users/{uid}.selectedOrganization.orgId`; `assignedOrgs` limits what can sync.
- Inventory and orgs are **read-only** from this app. Writes: cashflow, daily summaries, `users/{uid}` (`selectedOrganization`, `updatedTimestamp`), plus — as of the POS selling flow — new `sales` docs (`SaleService.addSale`, never edits/deletes an existing sale) and scoped `customers` stat bumps after a sale (`CustomerService.upsertCustomerAfterSale`: creates the doc on first sale, otherwise increments `totalSales`/`totalAmountSpent` and sets `lastPurchaseDate`). A new `heldBills` collection (hold-bill/draft carts) is fully read-write from this app.
- Data was created by a legacy (Dart/Flutter) app. This app reads it in place.

## 2. Collections

| Path | Doc ID | Service |
|---|---|---|
| `users/{uid}` | Firebase Auth uid | `UserService` |
| `organizations/{orgId}` | org id | `OrganizationService` |
| `organizations/{orgId}/inventory/{itemId}` | `InventoryItem.id` | `InventoryItemService` |
| `organizations/{orgId}/customers/{phone}` | phone number (write path added by `CustomerService.upsertCustomerAfterSale`; **⚠ verify** against pre-existing legacy docs) | `CustomerService` |
| `organizations/{orgId}/sales/{saleId}` | doc ID (not stored as a field) | `SaleService` |
| `organizations/{orgId}/cashflow/{txId}` | UUID string | `CashflowTransactionService` |
| `organizations/{orgId}/dailyCashflowSummaries/{dd-MM-yyyy}` | date string | `DailyCashflowSummaryService` |
| `organizations/{orgId}/heldBills/{id}` | UUID string | `HeldBillService` (new, read-write) |
| `organizations/{orgId}/customerLedger/{id}` | UUID string | `OrgCollectionService<CustomerLedgerEntry>` (new; signed dues entries: sale, payment, opening, advance, reversal) |
| `organizations/{orgId}/stockMovements/{id}` | UUID string | `OrgCollectionService<StockMovement>` (new; signed stock deltas with a reason) |
| `organizations/{orgId}/auditEvents/{id}` | UUID string | `OrgCollectionService<AuditEvent>` (new; append-only by convention — not enforced until rules exist) |
| `organizations/{orgId}/settings/org` | fixed id `org` | `OrgSettings`: profile (shop name, vertical, bill prefix, setup progress), tax, receipt, payments, theme (accent, Clean/Bold, font, lock), flags (org/store/role), permission matrix, plan. **Missing on legacy orgs** — the app treats that as "already set up" with defaults |
| `organizations/{orgId}/stores/{id}` | UUID string (`default` for the implicit single store) | `Store`: name, vertical, address, prefix, accent |
| ~~`organizations/{orgId}/members/{uid}`~~ | **Not used.** Members are read from `users` (`assignedOrgIds` contains the org) by `UsersMemberRepository`. Per-org role (owner/manager/cashier/accountant), store access, phone, salary and active flag live in the optional additive map `users/{uid}.orgMembership.{orgId}` (`OrgMembership`). Without an entry the role is derived from legacy `users.role`, which is never rewritten; empty store access means all stores |
| `organizations/{orgId}/suppliers/{id}` | UUID string | `Supplier`: name, phone, opening due (written by onboarding opening balances; purchases/ledger in a later phase) |
| `organizations/{orgId}/servicePackages/{id}` | UUID string | `ServicePackage`: name, details, price, sessions (0 = membership), validityDays |
| `organizations/{orgId}/customerPackages/{id}` | UUID string | `CustomerPackage`: package snapshot, customer phone/name, sessions/sessionsUsed, purchasedAt, validUntil, saleId. Created after a bill with a `package:` line is saved; "Use 1 session" increments `sessionsUsed` and writes an audit event |
| `organizations/{orgId}/orders/{id}` | UUID string | `Order`: number (`O-0001`, from the local count, so offline devices can collide like bill numbers), customer phone/name, details, total, advance + mode, readyBy, pickup/delivery, status `open`/`ready`/`delivered`/`cancelled`, readyAt/deliveredAt, saleId |
| `organizations/{orgId}/warrantyClaims/{id}` | UUID string | `WarrantyClaim`: saleId, billNumber, item id/name, customer phone, action `replace`/`repair`/`refund`, note |
| `organizations/{orgId}/categories/{id}` | UUID string | `ItemCategory`: name, sortOrder (billing chip order). Items point at it via `inventory.categoryId` |
| `organizations/{orgId}/purchases/{id}` | UUID string | `Purchase`: number (`P-001`), supplier id/name, isReturn, lines (item, qty, unit cost; empty for "total only"), total, paid + mode, note |
| `organizations/{orgId}/supplierLedger/{id}` | UUID string | `SupplierLedgerEntry`: supplierId, kind `purchase`/`payment`/`purchaseReturn`, signed amount (+ = shop owes more), mode, purchaseId. Owed = `Supplier.openingDue` + sum |
| `organizations/{orgId}/expenses/{id}` | UUID string | `Expense`: title, category, amount, mode `cash`/`upi`/`bank`, date, repeatsMonthly |
| `organizations/{orgId}/dayCloses/{dd-MM-yyyy}` | day key | `DayClose`: expected and counted cash, note, carryForward, closedBy/Name/At. Reopen soft-deletes it |
| `organizations/{orgId}/attendance/{dd-MM-yyyy_memberId}` | day + member | `AttendanceRecord`: status `present`/`half`/`absent`/`leave`, inAt, markedBy |
| `organizations/{orgId}/salaryPayments/{id}` | UUID string | `SalaryPayment`: member, month `yyyy-MM`, kind `salary`/`advance`, amount, mode |
| `invites/{orgId}_{email}` | org id + lowercased email | `MemberInvite` (top-level: the invitee doesn't know the org yet). Org, email, name, role (manager/cashier), stores, inviter, status `pending`/`accepted`/`declined`/`revoked`; no expiry. Matched to the invitee by verified email. Accepting writes `assignedOrgs`/`assignedOrgIds`/`orgMembership` on the invitee's `users` doc |
| `platform/config` | fixed | `PlatformConfig`: app-level flags (incl. `auth.*`), `minAppVersion`, default visual style, trial/free/grace limits. Written only by superAdmin from the console |

Every doc in a new org collection carries `updatedAt`, `isDeleted` and a server-set `serverUpdatedAt`.

**Cash book** (`CashBook`, writing the legacy `cashflow` collection): cash entries, expenses (once, when first saved), supplier payments and paid parts of purchases, salary and advances post a debit. Dues collected and order advances post a credit. Cash goes to the cash account; UPI, card and bank go to the bank account; credit is never posted. Closing a day also writes the legacy `dailyCashflowSummaries/{dd-MM-yyyy}` doc: `locked: true`, with the counted cash as the cash account's closing balance (and tomorrow's opening, when carried forward). A paid salary also creates a `Salary` expense. Bill sales are not copied into `cashflow`; screens add them from `sales`. Inventory writes now include item add/edit/delete, adjustments and purchases (explicit-field merge, as before).

**Dues and advances** (`DuesRepository`): collecting a due writes a `customerLedger` `payment` entry (negative amount), lowers the customer's `dueBalance` (floored at 0), adds a `cashflow` credit (`Sales Revenue`; card is booked to the bank account; credit never is) and an audit event. An order advance is booked as a cashflow credit when taken; delivering the order bills only the balance as a `custom-order-<orderId>` line, and saving that bill marks the order delivered.

**Bill side effects** (`SaleLifecycleRepository`): confirming a sale decrements each item's `inventory.currentStock` (merge write of explicit fields via `InventoryItemService.upsertInventoryItem`) with a `stockMovements` record, and puts any credit portion on the customer's ledger and `dueBalance`. Cancel reverses both; editing a bill applies the difference. Every cancel/edit writes an `auditEvents` doc. Not atomic: each step is retry-safe, but a crash between steps can leave stock and the bill out of step until fixed by hand.

Accounts are **embedded** in the org document (no subcollection). `InternalTransfer` has no Firestore collection. Collection-name constants: `FirebaseCollectionName.swift:10-17`; `"dailyCashflowSummaries"` is a literal.

## 3. Documents

Type column: TS = Firestore Timestamp, num = number.

### users/{uid} (`AppUser`)

| Field | Type | Notes |
|---|---|---|
| id | string | falls back to random UUID if missing |
| name, email, url, status | string | lenient decode, defaults |
| role | string | `standard`, `admin`, `manager`, `super_admin` |
| assignedOrgs | [OrganizationSnapshot] | |
| selectedOrganization | OrganizationSnapshot? | |
| createdAt | TS or **string** | legacy strings like `31 March 2026 at 19:53:12 UTC+05:30` |
| updatedAt | TS | |
| updatedTimestamp | num (epoch s) | written by app |
| isDeleted | bool | |

#### OrganizationSnapshot (embedded)

| Field | Type | Notes |
|---|---|---|
| orgId | string | |
| name | string | |
| accentColor | string | default `#FF5733` |

### organizations/{orgId} (`Organization`)

| Field | Type | Notes |
|---|---|---|
| id | string | |
| name | string | required |
| status | string | default `Active` |
| createdAt | TS | required |
| minVersion | string | default `1.0.0` |
| currentTheme | string | default `Default` |
| accentColor | string | default `#FF5733` |
| accounts | [Account] | embedded, no subcollection |
| establishedAtInMs | num | |
| updatedAt | TS | |
| isDeleted | bool | |

#### Account (embedded)

| Field | Type | Notes |
|---|---|---|
| id | string | |
| name | string | |
| type | string | `cash`, `bank`, `upi` |
| currentBalance | num | |
| updatedAt | TS | |
| isDeleted | bool | |

### inventory (`InventoryItem`, aliased `Category`)

Decoded with `try?`: a date stored as a string silently becomes nil.

| Field | Type | Notes |
|---|---|---|
| id | string | |
| name | string | default `Unknown Category` |
| currentStock | int | |
| billMachineNumber | int | |
| lastSoldDate | TS? | |
| isHotkey | bool | |
| updatedAt | TS? | |
| isDeleted | bool | |
| barcode | string | optional. Type inferred, ⚠ verify |
| sellPrice | num | optional. Type inferred, ⚠ verify |
| costPrice | num | optional. Type inferred, ⚠ verify |
| wholesalePrice | num | optional. Type inferred, ⚠ verify |
| categoryId | string | optional |
| unit | string | optional. Type inferred, ⚠ verify |
| lowStockThreshold | int | optional. Type inferred, ⚠ verify |
| imageURLs | [string] | optional. Type inferred, ⚠ verify |
| designCode | string | optional. Type inferred, ⚠ verify |
| variantsJSON | string | optional. Type inferred, ⚠ verify |
| warrantyMonths | int | optional. Type inferred, ⚠ verify |

### customers (`Customer`)

No `id` key. Dates decode from Timestamp into epoch-seconds in the model; Encodable is **not** symmetric.

| Field | Type | Notes |
|---|---|---|
| name | string | |
| phone | string | doc ID is the phone number |
| createdAt | TS | |
| lastPurchaseDate | TS | |
| totalSales | int | |
| totalAmountSpent | num | |
| updatedAt | TS | |
| isDeleted | bool | |
| creditLimit | num | optional. Type inferred, ⚠ verify |
| birthday | TS? | optional. Type inferred, ⚠ verify |
| priceTier | string | optional. Type inferred, ⚠ verify |
| notes | string | optional |
| whatsappReceipts | bool | optional. Type inferred, ⚠ verify |

### sales (`Sale`)

| Field | Type | Notes |
|---|---|---|
| staffId | string | default `Unknown` |
| customerPhone | string | |
| customerName | string | default `Walk-in` |
| items | [SaleItem] | embedded lines |
| subtotal | num | |
| overallDiscountPercent | num | |
| overallDiscountAmount | num | |
| roundOff | num | |
| netPayable | num | |
| payments | map PaymentMode → num | |
| timestamp | TS | |
| source | string | default `Unknown` |
| status | string | default `Completed` |
| whatsappStatus | string | default `unsent` |
| updatedAt | TS? | |
| isDeleted | bool | |
| cancelReason | string | optional. Type inferred, ⚠ verify |
| cancelledAt | TS? | optional. Type inferred, ⚠ verify |
| cancelledBy | string | optional. Type inferred, ⚠ verify |
| editReason | string | optional. Type inferred, ⚠ verify |
| editedAt | TS? | optional. Type inferred, ⚠ verify |
| storeId | string | optional |
| billNumber | string | optional. Type inferred, ⚠ verify |
| returnOfSaleId | string | optional, set on return bills |
| serverUpdatedAt | TS | server-set on new and edited docs |

#### SaleItem (embedded)

| Field | Type | Notes |
|---|---|---|
| cat_id | string | maps to categoryId. Prefixes `custom-` (quick item, not stocked) and `package:` (parlour package) never match an inventory doc |
| categoryName | string | |
| qty | num | |
| stickerPrice | num | |
| finalPrice | num | |
| discountType | string | `percentage`, `amount`, `finalPrice` |
| doneByStaffId, doneByName | string | optional, additive: parlour commission |
| warrantyMonths | int | optional, additive |
| variant | string | optional, additive: e.g. "2.4 · Ruby" |
| weight, unit | num, string | optional, additive: loose items. `qty` is 1 and `stickerPrice`/`finalPrice` hold the whole line amount, so legacy readers still total correctly |

Return bills (`source: "Return"`) carry `returnOfSaleId`, positive `qty`/amounts, and the refund in `payments` (`cash`, or `credit` = store credit, which lowers the customer's due). Totals subtract them. Exchanges are ordinary bills with negative-`qty` lines for the items taken back.
`PaymentMode`: `cash`, `upi`, `card`, `credit`.

### cashflow (`CashflowTransaction`)

| Field | Type | Notes |
|---|---|---|
| id | string | required |
| timestamp | TS | required |
| particulars | string | required |
| amount | num | required |
| transactionType | string | required: `credit`, `debit`, `unknown` |
| paymentMode | string | required: `cash`, `upi`, `unknown` |
| category | string | required |
| isDeleted | bool | required |
| updatedAt | TS | required |
| subCategory | string | optional |
| fromAccountId, toAccountId | string | optional, default `""` |
| person | string | optional |
| timestampInMs, updatedAtInMs | num | optional, default 0 |

### dailyCashflowSummaries (`DailyCashflowSummary`)

| Field | Type | Notes |
|---|---|---|
| id | string | `dd-MM-yyyy` |
| date | TS | |
| openingBalances | [AccountBalance] | required |
| closingBalances | [AccountBalance] | default `[]` |
| updatedAt | num | **num, not TS** |
| locked | bool | |

#### AccountBalance (embedded)

| Field | Type | Notes |
|---|---|---|
| id | string | |
| name | string | |
| balance | num | |

## 4. Enum raw values

- **CashflowCategory** (stored as display string): `Shop Setup`, `Sales Revenue`, `Inventory`, `Internal Transfer`, `Maintenance & Repairs`, `Miscellaneous`, `Utilities`, `Unknown`. Unrecognised → `.unknown`.
- **CashflowSubCategory**: Painting, Woodwork, Sales Revenue, Ready Stock, Internal Transfer, Pooja/Festival, General, Phone/Recharge, Electricity, Rent, Transport, Food, Cleaning, Other Setup, Packaging, Stationary, Online, AC, CCTV, Glass Work, Mobile, Internet, Ceiling, Unknown. Missing → `.unknown`.
- **Hardcoded account IDs** (`CashflowTransaction.swift:31-42`): cash `b5ca46b1-8bb6-4c02-a42e-5d8507c04735`, upi `6b4b14b1-b8cb-4f7f-8881-91852e85b938`.

## 5. Conventions

- **Timestamps are mixed**: Firestore Timestamp (most), epoch-seconds numbers (`AppUser.updatedTimestamp`, `DailyCashflowSummary.updatedAt`, customers in model), legacy strings (`AppUser.createdAt`).
- **`*InMs` fields** (`timestampInMs`, `updatedAtInMs`, `establishedAtInMs`) are written with `timeIntervalSince1970` (seconds) at `CashflowTransactionService.swift:56`. **⚠ verify** unit in legacy data.
- **Soft delete**: `isDeleted: Bool`. Queries do not filter it; deleted docs sync down. Remote soft delete exists only for cashflow (sets `isDeleted` + `updatedAt`, not `updatedAtInMs`).
- **Writes**: cashflow/summary add skips if the doc exists; update uses `setData(merge: true)` and stamps `updatedAt`.

## 6. Delta-sync queries

| Collection | Filter |
|---|---|
| cashflow | `updatedAt > t` |
| sales | `timestamp > t OR updatedAt > t OR serverUpdatedAt > t` (cancels and edits bump `updatedAt`/`serverUpdatedAt`, so they reach other devices) |
| customers | `updatedAt > t OR lastPurchaseDate > t` |
| inventory | `updatedAt > t OR lastSoldDate > t` |
| new org collections (`customerLedger`, `stockMovements`, `auditEvents`, …) | `serverUpdatedAt > t` (server commit time, immune to client clock drift) |

Cursors store the newest date seen across every field the query matches, and each fetch re-reads a 10-minute overlap window (`SyncCursor`). Re-reads are harmless because local writes are upserts.
| organizations | `id in [assigned] AND updatedAt > t` (≤30 ids; queries field `id`, not doc ID) |
| dailyCashflowSummaries | `updatedAt > Timestamp(t)` — **⚠ verify**: model treats `updatedAt` as number, a Timestamp comparison won't match numeric values |

OR / `in`+range queries may need composite indexes managed outside the repo.

## 7. Local SQLite mapping (SkipSQL, active)

Schema is versioned by `SchemaMigrations` (`ApoorvaOfflineStorage/SkipSQL/Migrations/SchemaMigrations.swift`), run through SkipSQL's `migrate` and tracked in `PRAGMA user_version`. Steps are append-only; never edit a shipped step.
Tables: `ItemCategory` (inventory), `Customer` (PK `phone`), `Sale`, `CashflowTransaction`, `DailyCashflowSummary`, `Organization`, `HeldBill`, `SyncState` (local only; cursor per table/collection), and `OrgDocument` (PK `collection, id`; one JSON payload per document for every new org collection, so adding a collection needs no migration).
Encoding: dates REAL epoch seconds; bools INT 0/1 (inventory uses TEXT "true"/"false"); nested arrays/maps as JSON TEXT. Users cached in `UserDefaults` (`user_{id}`). Writes go through SkipSQL upserts, not hand-written column lists, so new columns aren't reset to NULL on sync.

**Additive fields (v2 migration, all optional on Firestore and locally):**

| Model | Fields |
|---|---|
| Sale | `cancelReason`, `cancelledAt`, `cancelledBy`, `editReason`, `editedAt`, `storeId`, `billNumber`, `returnOfSaleId`, plus `serverUpdatedAt` on new/edited docs |
| InventoryItem | `barcode`, `sellPrice`, `costPrice`, `wholesalePrice`, `categoryId`, `unit`, `lowStockThreshold`, `imageURLs`, `designCode`, `variantsJSON`, `warrantyMonths` |
| Customer | `creditLimit`, `birthday`, `dueBalance` (local cache of the ledger total), `priceTier`, `notes`, `whatsappReceipts` |

## 8. Known quirks (⚠ verify / fix separately)

- Customer Firestore doc ID is the phone number (`CustomerService.upsertCustomerAfterSale` writes to `organizations/{orgId}/customers/{phone}`) — ⚠ verify this matches how the legacy app keyed existing docs before relying on it for updates (only creates/increments, never renames a doc).
- Sale `payments`: Swift dictionary keyed by an enum encodes as a flat array on write, so never write sales without a custom encoder — `SaleService.addSale` builds the payload by hand (`["payments": [mode.rawValue: amount]]`) instead of going through the generic `Firestore.Encoder()` path.
- Daily summary cursor saves `Date.now` instead of max `updatedAt` (`DailyCashflowSummaryRepository.swift:85-88`).
- ~~Local bugs~~ (fixed by the storage rewrite): inventory update/delete used table `Category`; customer delete used `WHERE id`; inventory wrote `updatedAt` from `lastSoldDate`; sales wrote `whatsappStatus` from `overallDiscountAmount`; customers required non-null dates.
- ~~Sale ids~~ (fixed): legacy sale docs have no `id` field, so every sale decoded with `id = ""` and collapsed into one local row. `FirestoreStoring.fetch` now fills `id` from the doc ID, and the v2 migration forces a full sales re-sync.
- ~~Sale payments read~~ (fixed): payments are stored as a string-keyed map; the decoder now reads that shape instead of expecting an array.
- ~~Sync cursors~~ (fixed): sales, customers and inventory picked the *oldest* date as the cursor (inverted comparator), and sales stored `updatedAt` while querying `timestamp`.
- `Customer.id` is now the phone number (it was a fresh UUID on every decode, so it couldn't be used to look a customer up).
- `FirestoreSyncService` appears to be unused.
- Planned designs in docs 03/08/10 (`orgs/{orgId}/stores`, `shopId`, claims, paise) do **not** match the live structure.

## 9. Compatibility rules (additive-only)

The live app and production data must not be affected.

1. Never rename, remove, or retype an existing field or collection.
2. New fields must be optional with a safe default; old readers must ignore them.
3. Never change doc ID formats (`dd-MM-yyyy`, UUIDs, uid).
4. Match the existing encoding when writing legacy-owned fields (Timestamp vs number). Do not "normalize" them.
5. Put new features in new collections/field names, not overloaded existing ones.
6. Writes to legacy collections are signed off only in these additive shapes:
   - `sales`: new docs (`SaleService.addSale`); status change to `"Cancelled"` with `cancelReason`/`cancelledBy`/`cancelledAt` (`updateSaleStatus`, never deletes); edits of lines/totals/payments with `editReason`/`editedAt` (`updateSale`).
   - `customers`: post-sale stat bumps (`upsertCustomerAfterSale`) and, from the customers screens, creating/updating a customer with the additive fields above.
   - `organizations/{newId}`: onboarding creates new org docs in the legacy shape (`OrganizationSetupService.createShop`); it never edits existing ones except the console's `status` change.
   - `users/{uid}`: onboarding and invite acceptance write the full profile for **new** accounts (and `assignedOrgs`/`selectedOrganization` when joining); legacy profiles are only updated, never replaced.
   - `inventory` and `organizations`: signed off for the inventory, shop setup and settings screens, additive optional fields only, `setData(merge: true)`; never retype or remove legacy fields.
   Anything broader needs its own sign-off. The legacy Dart app must tolerate `status: "Cancelled"` and unknown fields — ⚠ verify before shipping cancel.
7. Develop and test against the Firebase Emulator or a separate project, never production.
8. Don't deploy security rules or indexes without diffing against live config first.
9. Keep lenient decoders; never make a decoded field stricter.

## 10. Migration notes

- Version only new documents (e.g. `schemaVersion`); don't backfill legacy docs unless required.
- Any backfill: idempotent, batched, additive, run first against a copy/emulator, keep `updatedAt` semantics intact so delta sync picks changes up.
- Add a SkipSQL column-migration mechanism (e.g. a version table + `ALTER TABLE`) before any local schema change.

## 11. Repo gaps

- No `firestore.rules`, `firestore.indexes.json`, `firebase.json`, `.firebaserc` tracked. Export from the console into the repo (read-only) to baseline them.
- `app/Darwin/GoogleService-Info.plist` is committed. Confirm its project ID matches the legacy app's, and decide whether it should stay tracked.
