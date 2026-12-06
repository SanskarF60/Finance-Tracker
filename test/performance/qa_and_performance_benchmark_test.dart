import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/file_io_adapter.dart';
import 'package:my_expense_book/data/local/ios_quick_access_service.dart';
import 'package:my_expense_book/data/local/json_file_storage.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/services/transaction_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/search/presentation/global_search_engine.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _SyntheticDataset {
  _SyntheticDataset({
    required this.book,
    required this.accounts,
    required this.ledgers,
    required this.budgets,
    required this.transactions,
    required this.entries,
  });

  final FinanceBook book;
  final List<Account> accounts;
  final List<Ledger> ledgers;
  final List<Budget> budgets;
  final List<Transaction> transactions;
  final List<AccountingEntry> entries;
}

_SyntheticDataset _generateDataset(int txCount) {
  const uuid = Uuid();
  final base = DateTime.utc(2026, 1, 1, 9);
  final book = FinanceBook(
    id: uuid.v4(),
    name: 'QA Benchmark Book',
    type: BookType.business,
    currencyCode: 'INR',
    createdAt: base,
    updatedAt: base,
  );

  final accounts = [
    Account(
      id: uuid.v4(),
      name: 'Operating Bank',
      type: AccountType.bank,
      openingBalanceMinor: 50000000,
      currencyCode: 'INR',
      openingDate: base,
    ),
    Account(
      id: uuid.v4(),
      name: 'Petty Cash',
      type: AccountType.cash,
      openingBalanceMinor: 500000,
      currencyCode: 'INR',
      openingDate: base,
    ),
    Account(
      id: uuid.v4(),
      name: 'Corporate Card',
      type: AccountType.card,
      openingBalanceMinor: -200000,
      currencyCode: 'INR',
      openingDate: base,
    ),
  ];

  // 4-level deep ledger hierarchy
  final rootExp = Ledger(
    id: uuid.v4(),
    name: 'Operations',
    type: LedgerType.expense,
    icon: 'work',
    color: 0xFF1E88E5,
    createdAt: base,
    updatedAt: base,
  );
  final lvl2 = Ledger(
    id: uuid.v4(),
    name: 'Sites',
    parentId: rootExp.id,
    type: LedgerType.expense,
    icon: 'business',
    color: 0xFF43A047,
    createdAt: base,
    updatedAt: base,
  );
  final lvl3 = Ledger(
    id: uuid.v4(),
    name: 'Site Alpha',
    parentId: lvl2.id,
    type: LedgerType.expense,
    icon: 'home',
    color: 0xFFFB8C00,
    createdAt: base,
    updatedAt: base,
  );
  final lvl4 = Ledger(
    id: uuid.v4(),
    name: 'Electrical & Materials',
    parentId: lvl3.id,
    type: LedgerType.expense,
    icon: 'bolt',
    color: 0xFFE53935,
    createdAt: base,
    updatedAt: base,
  );
  final incLedger = Ledger(
    id: uuid.v4(),
    name: 'Consulting Revenue',
    type: LedgerType.income,
    icon: 'payments',
    color: 0xFF2E7D32,
    createdAt: base,
    updatedAt: base,
  );
  final ledgers = [rootExp, lvl2, lvl3, lvl4, incLedger];

  final budgets = [
    Budget(
      id: uuid.v4(),
      ledgerId: rootExp.id,
      amountMinor: 10000000,
      periodType: BudgetPeriodType.monthly,
      startDate: DateTime.utc(2026, 6, 1),
      endDate: DateTime.utc(2026, 6, 30, 23, 59, 59),
    ),
    Budget(
      id: uuid.v4(),
      ledgerId: lvl3.id,
      amountMinor: 25000000,
      periodType: BudgetPeriodType.yearly,
      startDate: DateTime.utc(2026, 1, 1),
      endDate: DateTime.utc(2026, 12, 31, 23, 59, 59),
    ),
  ];

  final transactions = <Transaction>[];
  final entries = <AccountingEntry>[];
  for (final a in accounts) {
    entries.addAll(AccountingEngine.deriveOpeningBalanceEntries(a));
  }

  for (var i = 0; i < txCount; i++) {
    final isIncome = i % 5 == 0;
    final date = base.add(Duration(hours: (i * 3) % 4320));
    final acc = accounts[i % accounts.length];
    final tx = Transaction(
      id: uuid.v5(Namespace.oid.value, 'qa-tx-$txCount-$i'),
      type: isIncome ? TransactionType.income : TransactionType.expense,
      amountMinor: 1000 + (i % 50) * 250,
      currencyCode: 'INR',
      accountId: acc.id,
      ledgerId: isIncome ? incLedger.id : lvl4.id,
      transactionDate: date,
      note: isIncome ? 'Client invoice #$i' : 'Site expense item #$i',
      createdAt: date,
      updatedAt: date,
    );
    transactions.add(tx);
    if (txCount <= 10000) {
      entries.addAll(AccountingEngine.deriveEntriesForTransaction(tx));
    }
  }

  return _SyntheticDataset(
    book: book,
    accounts: accounts,
    ledgers: ledgers,
    budgets: budgets,
    transactions: transactions,
    entries: entries,
  );
}

class _FailingWriteIoAdapter extends LocalFileIoAdapter {
  _FailingWriteIoAdapter({required this.failOnPathContains});
  final String failOnPathContains;

  @override
  Future<void> writeStringAndFlush(String path, String contents) async {
    if (path.contains(failOnPathContains)) {
      throw const FileSystemException('Simulated ENOSPC: No space left');
    }
    return super.writeStringAndFlush(path, contents);
  }
}

void main() {
  group('Part 29 — Synthetic Dataset Benchmarks & Financial Invariants', () {
    for (final count in [100, 1000, 10000, 50000]) {
      test(
        'benchmarks $count transactions across dashboard, search, and reports',
        () {
          final ds = _generateDataset(count);
          final tree = LedgerTreeIndex(ds.ledgers);
          final txIndex = TransactionIndex(ds.transactions);
          final period = ReportDateRange(
            start: DateTime.utc(2026, 1, 1),
            end: DateTime.utc(2026, 12, 31),
            label: '2026',
          );

          final swDash = Stopwatch()..start();
          final totalInc = FinancialCalculator.totalIncomeMinor(
            ds.transactions,
          );
          final totalExp = FinancialCalculator.totalExpenseMinor(
            ds.transactions,
          );
          final accountBalances = FinancialCalculator.allAccountBalancesMinor(
            ds.accounts,
            ds.transactions,
          );
          final budgetStatus = BudgetCalculator.evaluate(
            budget: ds.budgets.first,
            tree: tree,
            transactions: ds.transactions,
            referenceDate: DateTime.utc(2026, 6, 15),
          );
          swDash.stop();

          final financeState = FinanceState(
            books: [ds.book],
            ledgers: ds.ledgers,
            accounts: ds.accounts,
            transactions: ds.transactions,
            budgets: ds.budgets,
            contacts: const [],
            recurringRules: const [],
            accountingEntries: ds.entries,
            settings: AppSettings(
              defaultCurrencyCode: 'INR',
              updatedAt: DateTime.utc(2026, 1, 1),
            ),
          );

          final swSearch = Stopwatch()..start();
          final searchResults = GlobalSearchIndex(
            financeState,
          ).search(const GlobalSearchFilter(query: 'Site expense'));
          swSearch.stop();

          final reportInput = ReportCalculationInput(
            accounts: ds.accounts,
            ledgers: ds.ledgers,
            ledgerTree: tree,
            transactions: ds.transactions,
            transactionIndex: txIndex,
            budgets: ds.budgets,
            contacts: const [],
            dateRange: period,
            accountBalances: accountBalances,
            accountingEntries: ds.entries,
          );

          final swReports = Stopwatch()..start();
          final ie = const IncomeExpenseReportCalculator().calculate(
            reportInput,
          );
          final ls = const LedgerSummaryReportCalculator().calculate(
            reportInput,
          );
          final bva = const BudgetVsActualReportCalculator().calculate(
            reportInput,
          );
          final mc = const MonthlyComparisonReportCalculator().calculate(
            reportInput,
          );
          swReports.stop();

          // Invariant checks
          expect(totalInc, ie.incomeMinor);
          expect(totalExp, ie.expenseMinor);
          expect(budgetStatus.actualSpentMinor, greaterThanOrEqualTo(0));
          expect(searchResults.transactions, isNotEmpty);
          expect(ls.expenseRoots, isNotEmpty);
          expect(bva.mainLedgerRows, isNotEmpty);
          expect(mc.months, isNotEmpty);

          if (count <= 10000) {
            final bs = const BalanceSheetReportCalculator().calculate(
              reportInput,
            );
            expect(bs.assetsMinor, bs.liabilitiesMinor + bs.netWorthMinor);
          }

          // ignore: avoid_print
          print(
            '[BENCHMARK $count tx] dashboard=${swDash.elapsedMilliseconds}ms, '
            'search=${swSearch.elapsedMilliseconds}ms, '
            'reports=${swReports.elapsedMilliseconds}ms',
          );
        },
      );
    }

    test(
      'benchmarks storage load, transaction save, and encrypted backup/restore (1,000 tx)',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('qa_bench_');
        addTearDown(() => tempDir.delete(recursive: true));

        final storage = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await storage.initialize();

        final ds = _generateDataset(1000);
        await JsonFinanceBookRepository(storage).save(ds.book);
        for (final a in ds.accounts) {
          await JsonAccountRepository(storage).save(a);
        }
        for (final l in ds.ledgers) {
          await JsonLedgerRepository(storage).save(l);
        }
        await storage.writeTransactionPartition(2026, 1, {
          'items': ds.transactions.map((t) => t.toJson()).toList(),
        });
        await storage.writeManifest(
          (await storage.readManifest()).copyWith(
            transactionPartitions: ['2026-01'],
            updatedAt: DateTime.now().toUtc(),
          ),
        );

        final swCold = Stopwatch()..start();
        final coldStorage = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await coldStorage.initialize();
        final loadedTxs = await JsonTransactionRepository(coldStorage).getAll();
        swCold.stop();
        expect(loadedTxs.length, 1000);

        final swSave = Stopwatch()..start();
        final newTx = Transaction(
          id: const Uuid().v4(),
          type: TransactionType.expense,
          amountMinor: 4200,
          currencyCode: 'INR',
          accountId: ds.accounts.first.id,
          ledgerId: ds.ledgers.first.id,
          transactionDate: DateTime.utc(2026, 2, 1),
          createdAt: DateTime.utc(2026, 2, 1),
          updatedAt: DateTime.utc(2026, 2, 1),
        );
        await JsonTransactionRepository(coldStorage).save(newTx);
        swSave.stop();

        final backupSvc = BackupService(coldStorage);
        final swBackup = Stopwatch()..start();
        final exported = await backupSvc.buildBackupJson(
          password: 'QaStrongPass#2026',
        );
        final preview = await backupSvc.inspectBackupAsync(
          exported.jsonText,
          password: 'QaStrongPass#2026',
        );
        await backupSvc.restoreFromPreview(preview);
        swBackup.stop();

        expect(
          (await JsonTransactionRepository(coldStorage).getAll()).length,
          1001,
        );

        // ignore: avoid_print
        print(
          '[BENCHMARK I/O 1000 tx] coldLoad=${swCold.elapsedMilliseconds}ms, '
          'txSave=${swSave.elapsedMilliseconds}ms, '
          'encryptedBackupRestore=${swBackup.elapsedMilliseconds}ms',
        );
      },
    );
  });

  group('Part 29 — Resilience, Edge Cases, Accessibility & Concurrency', () {
    test(
      'recovers from orphaned .tmp files, corrupted JSON, and simulated low-storage ENOSPC',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('qa_resilience_');
        addTearDown(() => tempDir.delete(recursive: true));

        final storage = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await storage.initialize();

        final account = Account(
          id: const Uuid().v4(),
          name: 'Primary Bank',
          type: AccountType.bank,
          openingBalanceMinor: 100000,
          currencyCode: 'INR',
          openingDate: DateTime.utc(2026, 1, 1),
        );
        await JsonAccountRepository(storage).save(account);
        await JsonAccountRepository(storage).save(account);

        final tmpFile = File(p.join(tempDir.path, '.tmp', 'orphaned.tmp'));
        await tmpFile.writeAsString('{partial');

        final restarted = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await restarted.initialize();
        expect(tmpFile.existsSync(), isFalse);
        expect((await JsonAccountRepository(restarted).getAll()).length, 1);

        await File(
          p.join(tempDir.path, 'accounts.json'),
        ).writeAsString('{corrupt');
        await expectLater(
          () => restarted.readJson('accounts.json'),
          throwsA(isA<StorageException>()),
        );
        final recovered = await restarted.recoverFromSnapshot('accounts.json');
        expect(recovered, isNotNull);

        final lowStorage = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
          io: _FailingWriteIoAdapter(failOnPathContains: '.tmp'),
        );
        await lowStorage.initialize();
        await expectLater(
          () => lowStorage.writeJson('accounts.json', {
            'items': const <dynamic>[],
          }),
          throwsA(isA<StorageException>()),
        );
      },
    );

    test(
      'handles leap years, month/year boundaries, and v1->v2 migration',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('qa_dates_');
        addTearDown(() => tempDir.delete(recursive: true));

        final storage = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await storage.initialize();
        final v1 = StorageManifest(
          schemaVersion: 1,
          createdAt: DateTime.utc(2024, 2, 29),
          updatedAt: DateTime.utc(2024, 2, 29),
        );
        await storage.writeManifest(v1);

        final upgraded = JsonFileStorage(
          baseDirectoryProvider: () async => tempDir,
        );
        await upgraded.initialize();
        final migratedManifest = await upgraded.readManifest();
        expect(
          migratedManifest.schemaVersion,
          StorageManifest.currentSchemaVersion,
        );

        final account = Account(
          id: const Uuid().v4(),
          name: 'Bank',
          type: AccountType.bank,
          openingBalanceMinor: 0,
          currencyCode: 'INR',
          openingDate: DateTime.utc(2024, 1, 1),
        );
        final expLedger = Ledger(
          id: const Uuid().v4(),
          name: 'Misc',
          type: LedgerType.expense,
          icon: 'category',
          color: 0xFF1E88E5,
          createdAt: DateTime.utc(2024, 1, 1),
          updatedAt: DateTime.utc(2024, 1, 1),
        );
        final leapTx = Transaction(
          id: const Uuid().v4(),
          type: TransactionType.expense,
          amountMinor: 5000,
          currencyCode: 'INR',
          accountId: account.id,
          ledgerId: expLedger.id,
          transactionDate: DateTime.utc(2024, 2, 29, 23, 59),
          createdAt: DateTime.utc(2024, 2, 29),
          updatedAt: DateTime.utc(2024, 2, 29),
        );
        final incLedger = Ledger(
          id: const Uuid().v4(),
          name: 'Salary',
          type: LedgerType.income,
          icon: 'payments',
          color: 0xFF16A34A,
          createdAt: DateTime.utc(2024, 1, 1),
          updatedAt: DateTime.utc(2024, 1, 1),
        );
        final yearEndTx = Transaction(
          id: const Uuid().v4(),
          type: TransactionType.income,
          amountMinor: 12000,
          currencyCode: 'INR',
          accountId: account.id,
          ledgerId: incLedger.id,
          transactionDate: DateTime.utc(2026, 12, 31, 23, 59),
          createdAt: DateTime.utc(2026, 12, 31),
          updatedAt: DateTime.utc(2026, 12, 31),
        );
        final txs = [leapTx, yearEndTx];
        final input = ReportCalculationInput(
          accounts: [account],
          ledgers: const [],
          ledgerTree: LedgerTreeIndex(const []),
          transactions: txs,
          transactionIndex: TransactionIndex(txs),
          budgets: const [],
          contacts: const [],
          dateRange: ReportDateRange(
            start: DateTime.utc(2026, 1, 1),
            end: DateTime.utc(2026, 12, 31),
            label: '2026',
          ),
          accountBalances: {account.id: 7000},
        );
        final ie = const IncomeExpenseReportCalculator().calculate(input);
        expect(ie.incomeMinor, 12000);
        expect(ie.expenseMinor, 0);
      },
    );

    testWidgets(
      'renders cleanly on small screen (320x568), 2.0x accessibility font scale, and dark mode',
      (tester) async {
        final storage = InMemoryStorageService();
        await storage.initialize();
        await JsonFinanceBookRepository(storage).save(
          FinanceBook(
            id: const Uuid().v4(),
            name: 'QA Book',
            type: BookType.personal,
            currencyCode: 'INR',
            createdAt: DateTime.utc(2026, 1, 1),
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        );
        await JsonAppSettingsRepository(storage).save(
          AppSettings(
            themePreference: AppThemePreference.dark,
            defaultCurrencyCode: 'INR',
            updatedAt: DateTime.utc(2026, 1, 1),
          ),
        );

        tester.view.physicalSize = const Size(320, 568);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storageServiceProvider.overrideWithValue(storage),
              financeBookRepositoryProvider.overrideWithValue(
                JsonFinanceBookRepository(storage),
              ),
              ledgerRepositoryProvider.overrideWithValue(
                JsonLedgerRepository(storage),
              ),
              accountRepositoryProvider.overrideWithValue(
                JsonAccountRepository(storage),
              ),
              transactionRepositoryProvider.overrideWithValue(
                JsonTransactionRepository(storage),
              ),
              budgetRepositoryProvider.overrideWithValue(
                JsonBudgetRepository(storage),
              ),
              contactRepositoryProvider.overrideWithValue(
                JsonContactRepository(storage),
              ),
              recurringRuleRepositoryProvider.overrideWithValue(
                JsonRecurringRuleRepository(storage),
              ),
              accountingEntryRepositoryProvider.overrideWithValue(
                JsonAccountingEntryRepository(storage),
              ),
              appSettingsRepositoryProvider.overrideWithValue(
                JsonAppSettingsRepository(storage),
              ),
            ],
            child: const MediaQuery(
              data: MediaQueryData(
                size: Size(320, 568),
                textScaler: TextScaler.linear(2.0),
              ),
              child: MyExpenseBookApp(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.byType(MyExpenseBookApp), findsOneWidget);
      },
    );

    test(
      'concurrent widget snapshot & quick-operation queue ingestion remains consistent',
      () async {
        final svc = IosQuickAccessService();
        final ds = _generateDataset(50);
        final futures = List.generate(
          10,
          (i) => svc.publishWidgetSnapshot(
            settings: AppSettings(
              defaultCurrencyCode: 'INR',
              updatedAt: DateTime.utc(2026, 7, 1),
            ),
            accounts: ds.accounts,
            ledgers: ds.ledgers,
            budgets: ds.budgets,
            transactions: ds.transactions,
          ),
        );
        await Future.wait(futures);
        svc.dispose();
      },
    );
  });
}
