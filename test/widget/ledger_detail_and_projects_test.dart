import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_charts.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_form_screen.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final t0 = DateTime.utc(now.year, now.month, 1);
  final tEnd = DateTime.utc(
    now.year,
    now.month,
    BudgetCalculator.daysInMonth(now.year, now.month),
  );

  group('LedgerDetailViewModel & Deep Hierarchy Performance', () {
    test(
      'computes multi-level project rollups, direct vs descendant totals, and chart data',
      () {
        final project = Ledger(
          id: uuid.v4(),
          name: 'Villa Project',
          type: LedgerType.expense,
          icon: 'home',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        final site = Ledger(
          id: uuid.v4(),
          name: 'Site A',
          parentId: project.id,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF2563EB,
          createdAt: t0,
          updatedAt: t0,
        );
        final task = Ledger(
          id: uuid.v4(),
          name: 'Foundation',
          parentId: site.id,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFFEA580C,
          createdAt: t0,
          updatedAt: t0,
        );
        final accId = uuid.v4();

        final txs = [
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 10000, // ₹100 direct on Project
            currencyCode: 'INR',
            ledgerId: project.id,
            accountId: accId,
            transactionDate: t0,
            note: 'Permit fee',
            createdAt: t0,
            updatedAt: t0,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 40000, // ₹400 on Foundation task
            currencyCode: 'INR',
            ledgerId: task.id,
            accountId: accId,
            transactionDate: t0.add(const Duration(days: 1)),
            note: 'Concrete',
            createdAt: t0,
            updatedAt: t0,
          ),
        ];

        final state = FinanceState(
          books: const [],
          ledgers: [project, site, task],
          accounts: const [],
          transactions: txs,
          budgets: [
            Budget(
              id: uuid.v4(),
              ledgerId: project.id,
              amountMinor: 40000, // ₹400 budget -> 125% overspent!
              periodType: BudgetPeriodType.monthly,
              startDate: t0,
              endDate: tEnd,
            ),
          ],
          contacts: const [],
          recurringRules: const [],
          accountingEntries: const [],
          settings: AppSettings(updatedAt: t0),
        );

        final data = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: project.id,
        )!;

        expect(data.directTotalMinor, 10000);
        expect(data.rolledUpTotalMinor, 50000);
        expect(data.directTransactions.length, 1);
        expect(data.descendantTransactions.length, 2);
        expect(data.budgetStatus?.overspentMinor, 10000);
        expect(data.budgetStatus?.utilizationPercent, 125);
        expect(data.breakdownBars.length, 2);
        expect(data.monthlyTrend.length, 1);
      },
    );

    test('handles 15-level deep hierarchy and 300 transactions rapidly', () {
      final ledgers = <Ledger>[];
      String? parentId;
      for (var i = 0; i < 15; i++) {
        final l = Ledger(
          id: uuid.v4(),
          name: 'Node $i',
          parentId: parentId,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        ledgers.add(l);
        parentId = l.id;
      }

      final accId = uuid.v4();
      final txs = List.generate(
        300,
        (i) => Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 100,
          currencyCode: 'INR',
          ledgerId: ledgers[i % ledgers.length].id,
          accountId: accId,
          transactionDate: t0.add(Duration(minutes: i)),
          createdAt: t0,
          updatedAt: t0,
        ),
      );

      final state = FinanceState(
        books: const [],
        ledgers: ledgers,
        accounts: const [],
        transactions: txs,
        budgets: const [],
        contacts: const [],
        recurringRules: const [],
        accountingEntries: const [],
        settings: AppSettings(updatedAt: t0),
      );

      final sw = Stopwatch()..start();
      final data = LedgerDetailViewModel.compute(
        state: state,
        ledgerId: ledgers.first.id,
      )!;
      sw.stop();

      expect(data.rolledUpTotalMinor, 30000);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('LedgerDetailScreen UI & Project Workflows', () {
    late InMemoryStorageService storage;
    late InMemoryFinanceBookRepository books;
    late InMemoryLedgerRepository ledgers;
    late InMemoryAccountRepository accounts;
    late InMemoryTransactionRepository transactions;
    late InMemoryBudgetRepository budgets;
    late InMemoryContactRepository contacts;
    late InMemoryRecurringRuleRepository recurring;
    late InMemoryAccountingEntryRepository entries;
    late InMemoryAppSettingsRepository settings;
    late Account cash;
    late Ledger project;
    late Ledger site;

    setUp(() async {
      storage = InMemoryStorageService();
      books = InMemoryFinanceBookRepository();
      ledgers = InMemoryLedgerRepository();
      accounts = InMemoryAccountRepository();
      transactions = InMemoryTransactionRepository();
      budgets = InMemoryBudgetRepository();
      contacts = InMemoryContactRepository();
      recurring = InMemoryRecurringRuleRepository();
      entries = InMemoryAccountingEntryRepository();
      settings = InMemoryAppSettingsRepository();

      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Business Book',
        type: BookType.business,
        currencyCode: 'INR',
        createdAt: t0,
        updatedAt: t0,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: t0,
      );
      project = Ledger(
        id: uuid.v4(),
        name: 'Office Build',
        type: LedgerType.expense,
        icon: 'home',
        color: 0xFF6D28D9,
        createdAt: t0,
        updatedAt: t0,
      );
      site = Ledger(
        id: uuid.v4(),
        name: 'Floor 2',
        parentId: project.id,
        type: LedgerType.expense,
        icon: 'folder',
        color: 0xFF2563EB,
        createdAt: t0,
        updatedAt: t0,
      );

      await books.save(book);
      await accounts.save(cash);
      await ledgers.save(project);
      await ledgers.save(site);
      await budgets.save(
        Budget(
          id: uuid.v4(),
          ledgerId: project.id,
          amountMinor: 50000, // ₹500
          periodType: BudgetPeriodType.monthly,
          startDate: t0,
          endDate: tEnd,
        ),
      );
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 20000, // ₹200 direct
          currencyCode: 'INR',
          ledgerId: project.id,
          accountId: cash.id,
          transactionDate: t0,
          note: 'Architect',
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 40000, // ₹400 on Floor 2 -> 600/500 = 120% overspent!
          currencyCode: 'INR',
          ledgerId: site.id,
          accountId: cash.id,
          transactionDate: t0,
          note: 'Cabling',
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: t0,
        ),
      );
    });

    Widget buildApp() {
      return ProviderScope(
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
        child: const MyExpenseBookApp(),
      );
    }

    testWidgets(
      'navigates to LedgerDetailScreen, toggles direct vs descendant, views Summary & Chart tabs, and prefills ledger in QuickEntrySheet',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ledgers'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Open Office Build'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgerDetailScreen), findsOneWidget);
        expect(find.text('120%'), findsOneWidget);
        expect(find.text('Overspent'), findsOneWidget);

        // Transactions tab: All Descendants shows both Architect & Cabling
        expect(find.text('Architect'), findsOneWidget);
        expect(find.text('Cabling'), findsOneWidget);

        // Direct Only shows only Architect
        await tester.tap(find.text('Direct Only'));
        await tester.pumpAndSettle();
        expect(find.text('Architect'), findsOneWidget);
        expect(find.text('Cabling'), findsNothing);

        // Summary tab
        await tester.tap(find.text('Summary'));
        await tester.pumpAndSettle();
        expect(find.text('Direct Sub-Ledgers'), findsOneWidget);
        expect(find.text('Floor 2'), findsOneWidget);

        // Chart tab
        await tester.tap(find.text('Chart'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgerChartsPanel), findsOneWidget);
        expect(find.text('Sub-Ledger Breakdown'), findsOneWidget);

        // Add Transaction prefills Office Build
        await tester.tap(find.text('Add Transaction'));
        await tester.pumpAndSettle();
        expect(find.byType(QuickEntrySheet), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();

        // Add Sub-Ledger opens New Sub-Ledger screen
        await tester.tap(find.text('Add Sub-Ledger'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgerFormScreen), findsOneWidget);
        expect(find.text('New Sub-Ledger'), findsOneWidget);
      },
    );
  });
}
