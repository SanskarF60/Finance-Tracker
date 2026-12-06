# Test Plan — My Expense Book

## Test Layers

1. **Unit Tests (`test/unit/`)**
   - Pure Dart domain logic: integer minor-unit money math, ledger rollups, double-counting prevention, balance sheet derivation, JSON serialization, atomic writes, crash recovery, and migrations.
2. **Widget Tests (`test/widget/`)**
   - Root app rendering, theme modes, navigation shell, quick transaction entry sheet, and accessibility semantics.
3. **Integration Tests (`integration_test/`)**
   - End-to-end offline workflows on iOS Simulator / Android Emulator.

## Verification Commands

```bash
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test
```

## Part 01 Test Coverage

- `test/widget/app_launch_test.dart`: Verifies `MyExpenseBookApp` and `LaunchScreen` render cleanly with `ProviderScope` and zero startup exceptions.

## Part 02 Test Coverage

- `test/widget/design_system_test.dart`:
  - `themeModeProvider` switching across `system`, `dark`, and `light`.
  - `AppPrimaryButton`, `AppSecondaryButton` tap and loading states.
  - `AmountDisplay` integer minor-unit formatting and sign prefixes.
  - `BudgetProgressBar` overspent state (red indicator, actual `135%` text, `widthFactor == 1.0` without overflow).
  - `AppConfirmationDialog` and `AppBottomSheet` open/close interactions.
  - `FinancialSummaryCard`, `LedgerListTile`, `TransactionListTile`, `AppTextField`, `AppSelectorField`, `AppSkeletonListTile`, `AppEmptyState`, and `AppErrorState` rendering.
  - `ComponentShowcaseScreen` layout across small screen (`320x568`), large screen (`844x1200`), large accessibility text (`2.0x`), light theme, and dark theme.

## Part 03 Test Coverage

- `test/unit/json_file_storage_test.dart`:
  - First-time initialization, manifest creation, directory setup, and backup exclusion hook.
  - Read/write round trip and monthly transaction partition (`YYYY-MM.json`) indexing.
  - Concurrent write serialization (20 parallel writes).
  - Interrupted write cleanup (`.tmp/` cleanup and preservation of valid data).
  - Invalid JSON detection without silent overwrite + snapshot recovery (`recoverFromSnapshot`).
  - Missing file handling (`readJson` returns `null`, `readJsonRequired` throws `fileNotFound`).
  - Simulated disk-full (`ENOSPC`) and permission-denied (`EACCES`) error classification.
  - Unsafe path rejection (`..`, absolute paths, backslashes, internal directories, empty paths).
  - Schema migration v1 → v2 and downgrade rejection (`schemaMismatch`).
  - Multi-file `writeBatch` atomicity and crash recovery in `prepared` and `committing` journal phases.
  - Application restart persistence across fresh `JsonFileStorage` instances.

## Part 04 Test Coverage

- `test/unit/domain_models_test.dart`:
  - Serialization round-trips, value equality, `hashCode`, `copyWith`, and enum handling for `FinanceBook`, `Ledger`, `Account`, `Transaction`, `Budget`, `Contact`, `RecurringRule`, `AccountingEntry`, and `AppSettings`.
  - Rejection of invalid UUIDs, empty strings, invalid currency codes, zero/negative amounts, self-transfers, invalid date ranges, out-of-bounds integer ranges, and unknown enum values.
  - `LedgerHierarchyRules` cycle detection (self & multi-hop), `allowChildren`, type matching, and archive rules.
  - `TransactionRules` currency consistency, archived entity rejection, and ledger type compatibility.

## Part 05 Test Coverage

- `test/helpers/fake_repositories.dart`: In-memory repository implementations for UI and provider-override tests.
- `test/unit/repositories_and_state_test.dart`:
  - Full CRUD across JSON repositories, derived account balances, ledger spending rollups, and net worth.
  - Editing (including cross-month partition moves) and deleting transactions updating all derived providers.
  - `LedgerTreeIndex` ancestor/descendant/depth traversal, cycle detection, and referential integrity guards.
  - Error propagation, explicit `retry()` recovery, concurrent mutation serialization, and restart persistence.
  - Fake repository overrides with `ProviderContainer`.

## Part 06 Test Coverage

- `test/widget/navigation_and_setup_test.dart`:
  - First launch redirects to `FirstLaunchSetupScreen` with `INR` default, creates default book, Cash account, and expense/income ledgers.
  - Skip setup initializes default `INR` book and opens `HomeScreen`.
  - Repeated `FirstLaunchBootstrapper.ensureInitialized()` calls are idempotent.
  - Returning users bypass setup and go straight to `HomeScreen`.
  - 5 bottom navigation destinations (`Home`, `Activity`, `Add`, `Ledgers`, `Reports`), modal `QuickEntrySheet` on `Add`, `SettingsScreen` back navigation, and system back to `Home`.

## Part 07 Test Coverage

- `test/widget/accounts_management_test.dart`:
  - `MoneyInputParser` integer minor-unit parsing (positive, negative, decimals, commas, invalid inputs).
  - Empty state, creating Asset (`Bank`) and Liability (`Credit Card`, negative opening balance) accounts, verifying opening balances do not count as income.
  - Editing account details, archiving/unarchiving, derived balances from transactions, transaction history on `AccountDetailScreen`, and blocking deletion of accounts referenced by transactions.

## Part 08 Test Coverage

- `test/widget/ledgers_management_test.dart`:
  - Arbitrary-depth (6+ levels) iterative tree flattening (`LedgerTreeViewModel.buildVisibleTree`) and recent ledger extraction.
  - Creating main and sub-ledgers, duplicate names, expand/collapse all, flat view with breadcrumbs, `allowChildren: false` enforcement, archive/restore, and delete guard when referenced by children/transactions.
  - Moving a ledger in `LedgerFormScreen` via `LedgerSelectorSheet` with self/descendant exclusion and search.
  - Restart persistence of nested ledgers with `JsonFileStorage`.

## Part 09 Test Coverage

- `test/widget/quick_entry_test.dart`:
  - `AmountInputBuffer` digit, single-decimal, max-2-decimal, and backspace logic.
  - Zero-amount rejection, decimal expense & income entry via `NumericKeypad`, `Save & Add` repeat flow, and live account balance updates.
  - Double-submission prevention on rapid repeated taps.
  - Storage failure handling keeping the sheet open, displaying an error, and preserving entered input.
  - Unsaved changes confirmation dialog and draft preservation across dismiss/reopen.

## Part 10 Test Coverage

- `test/widget/transaction_management_test.dart`:
  - `ActivityFilterViewModel` filtering by type (`All`/`Income`/`Expense`/`Transfer`), date range, ledger subtree, account, search (note/ledger/reference), and date grouping.
  - Empty state, filter empty state, editing transaction amount (replacing financial effect), duplicating transactions, and deleting with Undo recalculating account balances.
  - Lazy rendering of a 200-transaction list without errors.
  - Cross-month storage partition move (`2026-12` → `2027-01`) via `JsonFileStorage`.

## Part 11 Test Coverage

- `test/widget/account_transfers_test.dart`:
  - Navigating to `TransferScreen` from `QuickEntrySheet`, rejecting zero/invalid amounts and self-transfers.
  - Normal transfer and transfer with linked fee updating source & destination balances atomically without counting the transfer as income or expense.
  - Insufficient balance warning and negative-balance confirmation for asset accounts.
  - Atomic rollback when fee persistence fails mid-operation.

## Part 12 Test Coverage

- `test/widget/home_dashboard_test.dart`:
  - New-user empty states (`No Budgets Configured`, `No Transactions Yet`) and quick add expense refreshing dashboard immediately.
  - Distinguishing all-time `Total Account Balance` from `Period Income`, `Period Expense`, and `Net Cash Movement`.
  - Period switching (`This Month` → `Last Month`), transfer exclusion from cash flow, hide/show amounts toggle (`••••••`), and navigation to `AccountsScreen`, `ActivityScreen`, and `TransactionDetailScreen`.

## Part 13 Test Coverage

- `test/widget/budget_management_test.dart`:
  - `BudgetCalculator` month boundaries, leap years (`Feb 29`), custom salary-day cycles (including day `31` clamping), yearly, and one-time project periods.
  - Nested ledger spending rollups, parent+child anti-double-counting in overall budget totals, child-exceeds-parent allocation warning, and overspent (`150%`) health state.
  - Creating, validating (zero-amount rejection), viewing overspent budget details, and deleting budgets in `BudgetsScreen`, `BudgetFormScreen`, and `BudgetDetailScreen`.

## Part 14 Test Coverage

- `test/widget/ledger_detail_and_projects_test.dart`:
  - Multi-level project hierarchy (`Project -> Site -> Task`) rollups, direct vs descendant totals, overspent budget metrics, and real-data chart buckets.
  - Deep hierarchy performance (15-level nesting with 300 transactions).
  - `LedgerDetailScreen` UI: breadcrumbs, overspent progress, `All Descendants` vs `Direct Only` toggle, `Summary` sub-ledger drilldown, `Chart` tab, `Add Transaction` ledger prefill, and `Add Sub-Ledger`.

## Part 15: Person and Vendor Management
- **Unit (`ContactTotals`)**: Verified expense summation into `totalPaidMinor` and income summation into `totalReceivedMinor`, ignoring transfers and other contacts, without debt/payable/receivable wording.
- **Widget (`ContactsScreen`, `ContactFormSheet`, `ContactDetailScreen`)**:
  - Verified empty state, adding a contact with type/phone/email, searching, editing, archiving/restoring, and filtering archived contacts.
  - Verified linked transaction history, Total Paid / Total Received summary cards, and deletion protection when linked transactions exist.
  - Verified optional contact selection in `QuickEntrySheet` and graceful display of missing/deleted contact references on `TransactionDetailScreen` and `ContactDetailScreen`.

## Part 16: Recurring Transactions
- **Unit (`RecurringCalculator`)**:
  - Verified daily, weekly, monthly, and yearly recurrence, month-end anchor clamping (Jan 31 -> Feb 28/29 -> Mar 31 -> Apr 30), and leap-year Feb 29 alignment.
  - Verified missed occurrence enumeration up to `asOf`, `endDate` deactivation, paused rule exclusion, and timezone/time-of-day normalization for deterministic `stableOccurrenceId`.
- **State & Idempotency (`FinanceStateNotifier`)**:
  - Verified confirmation-based recording by default (`autoRecordRecurringOnLaunch: false`).
  - Verified idempotent `confirmRecurringOccurrence` (no duplicate transactions) and optional auto-recording on app launch when explicitly enabled.
- **Widget (`RecurringScreen`, `RecurringFormScreen`)**:
  - Verified due occurrence confirmation, rule pause/resume, and creating a new recurring rule using presets.

## Part 17: Global Search
- **Unit & Performance (`GlobalSearchIndex`)**:
  - Verified empty query returns empty results, case-insensitive substring matching, safe handling of special characters, and inclusion of archived ledgers/accounts/contacts.
  - Verified combined filters (date range, amount range, transaction type, account, ledger subtree) and sorting by date/amount.
  - Verified 5,000-transaction indexing and search completes well under 1 second locally.
- **Widget (`GlobalSearchScreen`)**:
  - Verified recent searches display, clearing search history, 220ms debounced search into categorized results, and navigation to entity detail routes.

## Phase 3 Checkpoint & Part 18: Reports Dashboard
- **Phase 3 Checkpoint (`phase3_checkpoint_test.dart`)**:
  - Verified the exact `Construction` (`₹20,00,000`) -> `Site A` (`₹12,00,000` -> `Flooring`, `AC`, `Painting`, `Electrical`, `Other Work`) + `Site B` (`₹8,00,000`) hierarchy and spent/remaining totals (`Flooring`: `₹1,80,000`/`₹3,20,000`, `Site A`: `₹4,50,000`/`₹7,50,000`, `Site B`: `₹3,00,000`/`₹5,00,000`, `Construction`: `₹7,50,000`/`₹12,50,000`) across `BudgetCalculator`, `HomeDashboardViewModel`, `LedgerDetailViewModel`, and `LedgerDetailScreen`.
- **Part 18 Reports Dashboard (`reports_dashboard_test.dart`)**:
  - Verified all 7 report cards (`Balance Sheet`, `Income & Expenses`, `Ledger Summary`, `Budget vs Actual`, `Monthly Comparison`, `Cash Flow`, `Person / Vendor Ledger`) render with live derived local data and navigate to detail views.

## Part 19: Income and Expense Reports
- **Calculators (`IncomeExpenseReportCalculator`, `LedgerSummaryReportCalculator`)**:
  - Verified exclusion of opening balances (across Cash, Bank, Card, and Loan accounts) and internal transfers, counting each transaction once.
  - Verified all date filter presets (`thisMonth`, `lastMonth`, `last3Months`, `custom`), empty data, nested direct vs rolled-up totals, and immediate recalculation after transaction deletion.
- **Widget (`Income & Expenses`, `Ledger Summary`)**:
  - Verified Total Income/Expenses, Income vs Expenses chart, category breakdown drill-down to transactions, and Ledger Summary hierarchical expansion + Main/Sub-ledger views.

## Part 20: Budget vs Actual & Monthly Comparison
- **Budget vs Actual (`BudgetVsActualReportCalculator`, `ReportDetailScreen`)**:
  - Verified comparable period isolation (monthly budgets do not mix with lifetime/custom project budgets).
  - Verified nested parent/child anti-double-counting, overspending (`150%`), unbudgeted spending detection, and Main/Sub-Ledger views.
- **Monthly Comparison (`MonthlyComparisonReportCalculator`, `ReportDetailScreen`)**:
  - Verified monthly income/expense/net, missing months (`0`), zero previous-period handling (`null` percentage rendered as `—` without division by zero), and category-level comparison.

## Part 21: Accounting Engine and Balance Sheet
- **Double-Entry Engine (`AccountingEngine`)**:
  - Verified equal total debits and credits across opening balances, income, expenses, transfers, credit card liabilities, asset acquisitions, loans received/repaid, owner contributions/withdrawals, and explicit receivables/payables.
  - Verified idempotent migration of legacy accounts/transactions without double-posting, clean entry updates on edit, and entry removal on delete.
  - Verified `Assets = Liabilities + Equity`, exclusion of budgets from asset values, and zero fabrication of unrecorded receivables/payables.
- **UI (`BalanceSheetView`, `AdvancedAccountingSheet`)**:
  - Verified As-of date Balance Sheet rendering, Equity / Net Worth, `Balanced` badge, and posting advanced accounting entries.

## Part 22: Cash Flow and Vendor Reports
- **Cash Flow (`CashFlowReportCalculator`, `ReportDetailScreen`)**:
  - Verified opening/closing cash & bank balance reconciliation (`opening + netMovement == closing`), Operating/Investing/Financing classifications, exclusion of internal transfers between cash accounts, and exclusion of non-cash credit card purchases and receivable/payable accruals.
- **Vendor Report (`VendorReportCalculator`, `ReportDetailScreen`)**:
  - Verified payments, receipts, explicit opening/period receivables & payables, and outstanding balance without inferring debt from ordinary expenses, plus transaction history drill-down.

## Part 23: Backup and Restore
- **Security, Integrity & Recovery (`BackupService`)**:
  - Verified unencrypted and PBKDF2-HMAC-SHA256 + AES-256-GCM password-encrypted export/import round trips.
  - Verified rejection of wrong/missing passwords, malformed JSON, incompatible future schema versions, oversized (> 50 MB) payloads, and tampered SHA-256 checksums.
  - Verified v1 -> v2 schema migration, pre-restore recovery snapshot creation, and transactional rollback on interrupted storage replacement.
- **UI (`BackupScreen`)**:
  - Verified offline/sandbox notice, manual backup creation with date & byte size, and restore confirmation dialog.

## Part 24: CSV Export
- **CSV Generator & Security (`CsvExportService`)**:
  - Verified all 6 export types (All Transactions, Filtered Transactions, Ledger History, Budget vs Actual, Account History, Financial Report) with UTF-8 headers, ISO dates, currency codes, and exact decimal minor-unit formatting.
  - Verified RFC 4180 escaping for commas, quotes, and multiline notes, spreadsheet formula-injection mitigation (`=`, `+`, `-`, `@`, `\t`, `\r`) on user text fields, preservation of negative numeric amounts, empty report headers, and 5,000-transaction export performance.
- **UI & Share (`CsvExportScreen`)**:
  - Verified export type/date range selection, platform share sheet invocation, and temporary export file cleanup.

## Part 25: Security and Settings
- **Security (`SecurityService`, `AppLockGate`)**:
  - Verified salted stretched PIN hashing in platform-backed secure storage (`FlutterSecureStorage`), never storing plaintext PINs in JSON.
  - Verified configurable background lock timeout, app-switcher privacy shield, biometric cancellation fallback to PIN, and PIN verification.
- **Settings & Destructive Actions (`SettingsScreen`)**:
  - Verified all 9 settings sections (Appearance, Currency & Financial Periods, Default Account, Default Transaction Preferences, Security, Backup & Restore, Export, About & Privacy, Delete All Data).
  - Verified currency change restriction when financial records exist and full `Delete All Data` confirmation clearing all records, internal recovery copies, and PIN.

## Part 26: Local Notifications
- **Device-Local Notifications (`LocalNotificationService`, `SettingsScreen`, `MyExpenseBookApp`)**:
  - Verified permission is requested only when enabling a notification feature, and denied permission prevents enabling without scheduling alerts.
  - Verified generic lock-screen notification content by default (`genericNotificationContent: true`), hiding ledger names and monetary amounts.
  - Verified budget threshold (`>= 80%`) and exceeded (`>= 100%`) alerts with `notifiedAlertKeys` deduplication across repeated evaluations.
  - Verified disabling reminders cancels previously scheduled notifications, recurring schedules are capped at 32 slots, and notification tap payloads navigate to target routes.

## Part 27: iOS Quick Access
- **WidgetKit, App Intents & Coordinated Queue (`QuickAccessWidget`, `QuickAccessSharedStore`, `IosQuickAccessService`)**:
  - Verified durable, idempotent native-to-Flutter queue ingestion (`operationId` deduplication, invalid-amount rejection, default account/ledger fallback, and double-entry derivation) without allowing native extensions to overwrite Flutter JSON storage.
  - Verified privacy-aware widget snapshot generation redacting budget amounts when `appLockEnabled` or `hideAmountsInAppSwitcher` is enabled.
  - Verified `myexpensebook://quick-add?type=expense|income` and `myexpensebook://budgets` deep-link routing and `AppLockGate` enforcement when locked.
  - Verified `SettingsScreen` Back Tap instructions dialog accurately documents manual iOS Settings steps without claiming programmatic control.
  - Verified iOS Simulator build (`Runner` + `QuickAccessWidget.appex`) via `xcodebuild`. Note: physical Back Tap hardware triggers, live Siri voice invocation, and physical Lock Screen widget rendering require verification on a physical iPhone.

## Part 28: Android Quick Access
- **AppWidgets, Launcher Shortcuts, Quick Settings Tile & Deep Links (`QuickAccessSnapshotStore`, `QuickAccessWidgets`, `QuickExpenseTileService`, `MainActivity`)**:
  - Verified cold-launch deep links, warm-launch repeated intents, and `AppLockGate` enforcement after process termination.
  - Verified `AndroidManifest.xml` declares `QuickExpenseWidgetProvider`, `QuickIncomeWidgetProvider`, `BudgetSummaryWidgetProvider`, `shortcuts.xml`, and `QuickExpenseTileService` without requesting accessibility, SMS, or notification-listener permissions.
  - Verified Android debug APK build (`flutter build apk --debug`). Note: physical Android launcher/tile testing on a physical device is required before release.
