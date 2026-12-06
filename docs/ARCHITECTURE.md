# Architecture — My Expense Book

## Technology Stack

- **Framework:** Flutter (Channel stable `3.41.6`), Dart (`3.11.4`) with null safety
- **State Management:** Riverpod (`flutter_riverpod`)
- **Navigation:** GoRouter (`go_router`)
- **Formatting & Utilities:** `intl`, `uuid`, `path_provider`
- **Linting:** `flutter_lints` with strict type-safety analyzer options (`strict-casts`, `strict-inference`, `strict-raw-types`)

## Temporary Application Identifiers

- **Android `applicationId` / `namespace`:** `com.myexpensebook.app.my_expense_book`
- **iOS `PRODUCT_BUNDLE_IDENTIFIER`:** `com.myexpensebook.app.myExpenseBook`

## Layer Separation

```
lib/
  app/          # Root app widget, GoRouter configuration, ThemeData
  core/         # Shared constants, error types, formatters, reusable UI widgets
  domain/       # Pure Dart entities, value objects, repository interfaces, financial services
  data/         # Private JSON persistence, atomic file writer, serialized mutex, migrations, repository impls
  features/     # Feature-first presentation modules (home, activity, quick_add, ledgers, reports, budgets, projects, accounts, settings)
```

### Dependency Rules

1. **UI (`features/`, `app/`)** depends on `domain/` and `core/`, and reads/writes state via Riverpod providers. UI never accesses `dart:io` or JSON files directly.
2. **Domain (`domain/`)** is pure Dart (no Flutter UI imports, no persistence implementation details).
3. **Data (`data/`)** implements `domain/repositories/` using private local JSON files via `path_provider` and serialized atomic writes.

## Security & Privacy Constraints

- No database engine (no SQLite, Hive, Isar, Firebase, Supabase).
- No network permissions or remote API calls.
- Cloud backup disabled on Android (`android:allowBackup="false"`, `android:fullBackupContent="false"` in `AndroidManifest.xml`).
- **iOS backup exclusion:** `PlatformBackupExclusionService` invokes `com.myexpensebook.app/storage_backup` in `ios/Runner/AppDelegate.swift` to set `URLResourceValues.isExcludedFromBackup = true` (`NSURLIsExcludedFromBackupKey`) on the private storage root.

## Storage Engine (`lib/data/local/`, `lib/data/migrations/`)

- `StorageService` / `JsonFileStorage`: Private application support directory (`getApplicationSupportDirectory()/my_expense_book` or injectable directory for tests).
- `SerializedTaskQueue`: FIFO mutex serializing all storage mutations.
- `StoragePathValidator`: Rejects empty, absolute, backslash, traversal (`..`), and reserved internal directory paths.
- `WriteAheadJournal`: Two-phase (`prepared` -> `committing`) journal for multi-file `writeBatch` operations.
- `SchemaMigrationRunner`: Sequential forward migrations (`fromVersion` -> `toVersion`), rejecting downgrades.
- `StorageException`: Distinguishes `fileNotFound`, `invalidJson`, `permissionDenied`, `diskFull`, `unsafePath`, `schemaMismatch`, `migrationFailed`, `corruptedData`, and `ioError`.

## Repositories, Indexes & State Management

- **Domain Repository Interfaces (`lib/domain/repositories/repositories.dart`):** Pure Dart CRUD contracts for all 9 entities.
- **JSON Repository Implementations (`lib/data/repositories/json_repositories.dart`):** Backed by `StorageService`, enforcing referential integrity (account/ledger/contact existence, hierarchy cycles, delete guards) and atomic cross-month `writeBatch` moves when editing transaction dates.
- **Pure Domain Indexes & Calculator (`lib/domain/services/`):**
  - `LedgerTreeIndex`: Fast ancestor, descendant, and sorted child traversal.
  - `TransactionIndex`: Sorted date index, account index, ledger index, and deduplicated subtree lookup.
  - `FinancialCalculator`: Integer minor-unit derivation of account balances, rolled-up ledger spending, total income/expense (excluding transfers & opening balances), and net worth. Calculated totals are never stored as authoritative data.
- **Riverpod State (`lib/app/state/finance_providers.dart`):** `FinanceStateNotifier` serializes mutations, propagates errors for explicit `retry()`, and feeds derived providers (`accountBalancesProvider`, `ledgerSpendingProvider`, `totalIncomeProvider`, `totalExpenseProvider`, `netWorthProvider`).
