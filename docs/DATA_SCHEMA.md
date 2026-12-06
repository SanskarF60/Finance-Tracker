# Data Schema — My Expense Book

## Storage Strategy

- **Format:** Private local JSON files in `<ApplicationSupport>/my_expense_book/` (via `path_provider`), excluded from cloud backup on both Android and iOS.
- **Identifiers:** UUID v4 (`uuid` package) for all entities.
- **Monetary Representation:** Integer minor currency units (e.g., cents/paise) paired with ISO 4217 currency codes.
- **Schema Versioning & Migrations:** `manifest.json` carries `schemaVersion` (`1` initially) and `SchemaMigrationRunner` executes sequential forward migrations, rejecting downgrades.
- **Concurrency & Crash Safety:**
  - All mutations are serialized through `SerializedTaskQueue`.
  - Single-file writes stage to `.tmp/`, flush to disk, validate JSON round-trip, snapshot the previous valid file to `.snapshots/`, and atomically `rename` to the target.
  - Multi-file `writeBatch` uses `.journal/pending_batch.json` (`prepared` -> `committing`) for startup crash recovery.
  - Corrupted JSON files are never silently reset or overwritten; `readJson` throws `StorageException(invalidJson)` and explicit recovery can restore from `.snapshots/`.

## Directory Layout

```
<root>/
  manifest.json
  transactions/
    YYYY-MM.json        # Monthly partitioned transaction files
  .tmp/                 # Ephemeral staging files (cleaned on startup)
  .snapshots/           # Last-known-valid .bak.json snapshots
  .journal/
    pending_batch.json  # Write-ahead recovery journal for multi-file batches
```

## `manifest.json` Schema (v1)

```json
{
  "schemaVersion": 1,
  "activeBookId": null,
  "createdAt": "2026-12-06T00:00:00.000Z",
  "updatedAt": "2026-12-06T00:00:00.000Z",
  "transactionPartitions": ["2026-12"]
}
```

## Domain Entity Schemas (`lib/domain/entities/`)

All timestamps are serialized in UTC ISO-8601 format. All identifiers are UUIDs. All monetary values are integer minor currency units (`int`).

### 1. `FinanceBook`
- `id` (UUID), `name` (non-empty string), `type` (`personal` | `business`), `currencyCode` (ISO 4217 3-letter uppercase), `isArchived` (bool), `createdAt`, `updatedAt` (`updatedAt >= createdAt`).

### 2. `Ledger`
- `id` (UUID), `name` (non-empty string), `parentId` (nullable UUID, `!= id`), `type` (`income` | `expense` | `asset` | `liability` | `equity`), `icon` (string), `color` (int), `allowChildren` (bool), `sortOrder` (int `>= 0`), `isArchived` (bool), `createdAt`, `updatedAt`.
- **Hierarchy Rules (`LedgerHierarchyRules`):** No self-references or multi-hop cycles; parent must exist, have `allowChildren == true`, match `type`, and cannot be archived while attaching an active child.

### 3. `Account`
- `id` (UUID), `name` (non-empty string), `type` (`cash` | `bank` | `card` | `wallet` | `loan` | `other`), `openingBalanceMinor` (int, not counted as income), `currencyCode` (ISO 4217), `openingDate`, `isArchived` (bool).

### 4. `Transaction`
- `id` (UUID), `type` (`income` | `expense` | `transfer` | `adjustment`), `amountMinor` (int: `> 0` for `income`/`expense`/`transfer`; `!= 0` for `adjustment`), `currencyCode` (ISO 4217), `ledgerId` (nullable UUID; required for non-transfers), `accountId` (UUID), `destinationAccountId` (nullable UUID; required and `!= accountId` for `transfer`, `null` otherwise), `contactId` (nullable UUID), `transactionDate`, `note` (nullable string), `referenceNumber` (nullable string), `createdAt`, `updatedAt`.
- **Relationship Rules (`TransactionRules`):** Currency must match `FinanceBook.currencyCode` and accounts; active accounts/ledgers required for new entries; `income` requires `LedgerType.income`, `expense` requires `LedgerType.expense`.

### 5. `Budget`
- `id` (UUID), `ledgerId` (UUID), `amountMinor` (int `> 0`), `periodType` (`weekly` | `monthly` | `quarterly` | `yearly` | `custom`), `startDate`, `endDate` (`endDate >= startDate`), `cycleStartDay` (nullable int `1..31`), `isActive` (bool).

### 6. `Contact`
- `id` (UUID), `name` (non-empty string), `type` (`merchant` | `customer` | `vendor` | `person` | `other`), `email` (nullable string), `phone` (nullable string), `notes` (nullable string), `isArchived` (bool), `createdAt`, `updatedAt`.

### 7. `RecurringRule`
- `id` (UUID), `name` (non-empty string), `transactionType` (`TransactionType`), `amountMinor` (int `> 0`), `currencyCode` (ISO 4217), `ledgerId` (nullable UUID), `accountId` (UUID), `destinationAccountId` (nullable UUID), `contactId` (nullable UUID), `frequency` (`daily` | `weekly` | `monthly` | `yearly`), `interval` (int `>= 1`), `startDate`, `endDate` (nullable, `>= startDate`), `nextRunDate` (`>= startDate`), `isActive` (bool), `createdAt`, `updatedAt`.

### 8. `AccountingEntry`
- `id` (UUID), `transactionId` (nullable UUID), `accountId` (UUID), `ledgerId` (UUID), `direction` (`debit` | `credit`), `amountMinor` (int `> 0`), `currencyCode` (ISO 4217), `entryDate`, `memo` (nullable string), `isAdjustment` (bool), `createdAt`.

### 9. `AppSettings`
- `themePreference` (`system` | `light` | `dark`), `activeBookId` (nullable UUID), `defaultCurrencyCode` (ISO 4217), `firstDayOfWeek` (int `1..7`), `updatedAt`.
