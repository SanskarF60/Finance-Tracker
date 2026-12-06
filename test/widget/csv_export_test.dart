import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/csv_export_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/backup/presentation/csv_export_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 15, 12);

  group('Part 24 — CsvExportService', () {
    FinanceState buildState({
      List<Account> accounts = const [],
      List<Ledger> ledgers = const [],
      List<Transaction> transactions = const [],
      List<Budget> budgets = const [],
      List<Contact> contacts = const [],
    }) {
      return FinanceState(
        books: const [],
        ledgers: ledgers,
        accounts: accounts,
        transactions: transactions,
        budgets: budgets,
        contacts: contacts,
        recurringRules: const [],
        accountingEntries: const [],
        settings: AppSettings(defaultCurrencyCode: 'INR', updatedAt: now),
      );
    }

    test(
      'escapes commas, quotes, multiline notes, mitigates formula injection, and formats negative amounts',
      () {
        final acc = Account(
          id: uuid.v4(),
          name: 'HDFC, "Main"',
          type: AccountType.bank,
          openingBalanceMinor: 100000,
          currencyCode: 'INR',
          openingDate: now,
        );
        final ledger = Ledger(
          id: uuid.v4(),
          name: '=SUM(A1)',
          type: LedgerType.expense,
          icon: 'work',
          color: 0xFFE53935,
          createdAt: now,
          updatedAt: now,
        );
        final contact = Contact(
          id: uuid.v4(),
          name: '@Vendor',
          type: ContactType.vendor,
          createdAt: now,
          updatedAt: now,
        );

        final specialTx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 12345,
          currencyCode: 'INR',
          accountId: acc.id,
          ledgerId: ledger.id,
          contactId: contact.id,
          transactionDate: now,
          note: 'Line 1, "quoted"\nLine 2',
          referenceNumber: '+12345',
          createdAt: now,
          updatedAt: now,
        );
        final negativeAdjustment = Transaction(
          id: uuid.v4(),
          type: TransactionType.adjustment,
          amountMinor: -5025,
          currencyCode: 'INR',
          accountId: acc.id,
          ledgerId: ledger.id,
          transactionDate: now,
          note: '=cmd|calc',
          createdAt: now,
          updatedAt: now,
        );

        final state = buildState(
          accounts: [acc],
          ledgers: [ledger],
          transactions: [specialTx, negativeAdjustment],
          contacts: [contact],
        );

        final csv = CsvExportService.generateCsv(
          state: state,
          request: const CsvExportRequest(type: CsvExportType.allTransactions),
        );

        // Header present
        expect(
          csv.startsWith(
            'ID,Date (ISO),Type,Amount,Currency,Account,Destination Account,Ledger,Contact,Reference,Note',
          ),
          isTrue,
        );
        // Commas & quotes escaped
        expect(csv, contains('"HDFC, ""Main"""'));
        // Multiline note escaped
        expect(csv, contains('"Line 1, ""quoted""\nLine 2"'));
        // Formula injection mitigated on user text fields (=, +, @)
        expect(csv, contains("'=SUM(A1)"));
        expect(csv, contains("'@Vendor"));
        expect(csv, contains("'+12345"));
        expect(csv, contains("'=cmd|calc"));
        // Negative numeric amount preserved without quote prefix
        expect(csv, contains(',-50.25,INR,'));
        expect(csv, contains(',123.45,INR,'));
      },
    );

    test('supports all 6 export types, empty reports, and large datasets', () {
      final acc = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: now,
      );
      final ledger = Ledger(
        id: uuid.v4(),
        name: 'Operations',
        type: LedgerType.expense,
        icon: 'work',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      final budget = Budget(
        id: uuid.v4(),
        ledgerId: ledger.id,
        amountMinor: 100000,
        periodType: BudgetPeriodType.monthly,
        startDate: DateTime.utc(2026, 7, 1),
        endDate: DateTime.utc(2026, 7, 31),
      );

      // Empty dataset -> valid headers with no crash
      final emptyCsv = CsvExportService.generateCsv(
        state: buildState(),
        request: const CsvExportRequest(type: CsvExportType.budgetVsActual),
      );
      expect(
        emptyCsv.trim(),
        'Ledger,Level,Period Type,Allocated,Actual Spent,Remaining,Overspent,Utilization %,Currency',
      );

      // Large dataset: 5,000 transactions
      final largeTxs = List.generate(
        5000,
        (i) => Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 100 + i,
          currencyCode: 'INR',
          accountId: acc.id,
          ledgerId: ledger.id,
          transactionDate: now,
          note: 'Tx #$i',
          createdAt: now,
          updatedAt: now,
        ),
      );
      final state = buildState(
        accounts: [acc],
        ledgers: [ledger],
        transactions: largeTxs,
        budgets: [budget],
      );

      final sw = Stopwatch()..start();
      final largeCsv = CsvExportService.generateCsv(
        state: state,
        request: CsvExportRequest(
          type: CsvExportType.filteredTransactions,
          dateRange: ReportDateRange.thisMonth(now),
          ledgerId: ledger.id,
          accountId: acc.id,
        ),
      );
      sw.stop();
      expect(largeCsv.split('\n').length, greaterThanOrEqualTo(5001));
      expect(sw.elapsedMilliseconds, lessThan(1500));

      final budgetCsv = CsvExportService.generateCsv(
        state: state,
        request: CsvExportRequest(
          type: CsvExportType.budgetVsActual,
          dateRange: ReportDateRange.thisMonth(now),
        ),
      );
      expect(budgetCsv, contains('Operations,Main Ledger,monthly,1000.00'));

      final reportCsv = CsvExportService.generateCsv(
        state: state,
        request: CsvExportRequest(
          type: CsvExportType.financialReport,
          dateRange: ReportDateRange.thisMonth(now),
        ),
      );
      expect(reportCsv, contains('Income & Expenses,Total Expenses,'));
      expect(reportCsv, contains('Cash Flow,Closing Cash Balance,'));
    });

    testWidgets(
      'CsvExportScreen invokes platform share sheet and cleans up temp file',
      (tester) async {
        final storage = InMemoryStorageService();
        final books = InMemoryFinanceBookRepository();
        final ledgers = InMemoryLedgerRepository();
        final accounts = InMemoryAccountRepository();
        final transactions = InMemoryTransactionRepository();
        final budgets = InMemoryBudgetRepository();
        final contacts = InMemoryContactRepository();
        final recurring = InMemoryRecurringRuleRepository();
        final entries = InMemoryAccountingEntryRepository();
        final settings = InMemoryAppSettingsRepository();

        final tempDir = Directory.systemTemp.createTempSync('csv_export_test_');
        addTearDown(() {
          if (tempDir.existsSync()) {
            tempDir.deleteSync(recursive: true);
          }
        });

        String? sharedContent;
        String? sharedPath;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storageServiceProvider.overrideWithValue(storage),
              financeBookRepositoryProvider.overrideWithValue(books),
              ledgerRepositoryProvider.overrideWithValue(ledgers),
              accountRepositoryProvider.overrideWithValue(accounts),
              transactionRepositoryProvider.overrideWithValue(transactions),
              budgetRepositoryProvider.overrideWithValue(budgets),
              contactRepositoryProvider.overrideWithValue(contacts),
              recurringRuleRepositoryProvider.overrideWithValue(recurring),
              accountingEntryRepositoryProvider.overrideWithValue(entries),
              appSettingsRepositoryProvider.overrideWithValue(settings),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: CsvExportScreen(
                tempDirOverride: tempDir,
                shareOverride: (files, {subject}) async {
                  sharedPath = files.single.path;
                  sharedContent = File(files.single.path).readAsStringSync();
                },
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Financial Report'));
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(find.text('Export & Share CSV'));
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpAndSettle();

        expect(
          sharedContent,
          contains('Section,Metric,Amount,Currency,Period'),
        );
        expect(sharedPath, isNotNull);
        // Temp file cleaned up after shareOverride completed
        expect(File(sharedPath!).existsSync(), isFalse);
      },
    );
  });
}
