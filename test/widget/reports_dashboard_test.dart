import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounts/presentation/account_detail_screen.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:my_expense_book/features/reports/presentation/reports_screen.dart';
import 'package:my_expense_book/features/reports/presentation/widgets/report_components.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();

  group('ReportDateRange Policy & Reusable Components', () {
    test('enforces inclusive calendar-day UTC boundaries across presets', () {
      final range = ReportDateRange.custom(
        DateTime(2026, 6, 1),
        DateTime(2026, 6, 30),
      );
      expect(range.contains(DateTime.utc(2026, 6, 1, 0, 0)), isTrue);
      expect(range.contains(DateTime.utc(2026, 6, 30, 23, 59, 59)), isTrue);
      expect(range.contains(DateTime.utc(2026, 5, 31, 23, 59, 59)), isFalse);
      expect(range.contains(DateTime.utc(2026, 7, 1, 0, 0)), isFalse);
    });

    testWidgets('renders reusable report components cleanly', (tester) async {
      var selected = ReportDateRange.thisMonth();
      var drilled = false;
      var resetTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: ListView(
              children: [
                ReportDateRangeSelector(
                  selectedRange: selected,
                  onChanged: (next) => selected = next,
                ),
                const ReportSummaryCard(
                  label: 'Net Worth',
                  minorUnits: 75000,
                  currencyCode: 'INR',
                ),
                const ReportChartContainer(
                  title: 'Trend Chart',
                  subtitle: 'Last 6 months',
                  child: Text('Chart body'),
                ),
                const ReportFinancialTable(
                  headers: ['Month', 'Net'],
                  rows: [
                    ReportTableRowData(label: 'Jun 2026', cells: ['500.00']),
                  ],
                  footerRow: ReportTableRowData(
                    label: 'Total',
                    cells: ['500.00'],
                  ),
                ),
                ReportDrillDownList(
                  title: 'Accounts',
                  items: [
                    ReportDrillDownItem(
                      title: 'HDFC Bank',
                      amountMinor: 75000,
                      currencyCode: 'INR',
                      onTap: () => drilled = true,
                    ),
                  ],
                ),
                ReportEmptyState(
                  title: 'No data',
                  description: 'Try another period',
                  onResetRange: () => resetTapped = true,
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Last Month'), findsOneWidget);
      await tester.tap(find.text('Last Month'));
      expect(selected.label, 'Last Month');

      expect(find.text('Trend Chart'), findsOneWidget);
      expect(find.text('Jun 2026'), findsOneWidget);
      expect(find.text('Total'), findsOneWidget);

      await tester.tap(find.text('HDFC Bank'));
      expect(drilled, isTrue);

      await tester.ensureVisible(find.text('Reset Date Range'));
      await tester.tap(find.text('Reset Date Range'));
      expect(resetTapped, isTrue);
    });
  });

  group('Part 18 — Reports Dashboard & Navigation', () {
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
    late Account bank;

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
        createdAt: now,
        updatedAt: now,
      );
      await books.save(book);

      bank = Account(
        id: uuid.v4(),
        name: 'HDFC Bank',
        type: AccountType.bank,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: now,
      );
      final loan = Account(
        id: uuid.v4(),
        name: 'Equipment Loan',
        type: AccountType.loan,
        openingBalanceMinor: 25000,
        currencyCode: 'INR',
        openingDate: now,
      );
      await accounts.save(bank);
      await accounts.save(loan);

      final ops = Ledger(
        id: uuid.v4(),
        name: 'Operations',
        type: LedgerType.expense,
        icon: 'work',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      await ledgers.save(ops);

      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 15000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: ops.id,
          transactionDate: now,
          note: 'Office supplies',
          createdAt: now,
          updatedAt: now,
        ),
      );

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );
    });

    testWidgets(
      'renders all 7 report cards, drills down from Balance Sheet, and identifies unimplemented reports',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final router = GoRouter(
          initialLocation: '/reports',
          routes: [
            GoRoute(
              path: '/reports',
              builder: (context, state) => const ReportsScreen(),
            ),
            GoRoute(
              path: '/reports/:slug',
              builder: (context, state) =>
                  ReportDetailScreen(reportSlug: state.pathParameters['slug']!),
            ),
            GoRoute(
              path: '/accounts/:id',
              builder: (context, state) =>
                  AccountDetailScreen(accountId: state.pathParameters['id']!),
            ),
          ],
        );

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
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Understand where your money goes.'), findsOneWidget);
        expect(find.text('Balance Sheet'), findsOneWidget);
        expect(find.text('Income & Expenses'), findsOneWidget);
        expect(find.text('Ledger Summary'), findsOneWidget);
        expect(find.text('Budget vs Actual'), findsOneWidget);
        expect(find.text('Monthly Comparison'), findsOneWidget);
        expect(find.text('Cash Flow'), findsOneWidget);
        expect(find.text('Person / Vendor Ledger'), findsOneWidget);

        // Navigate to Balance Sheet and drill down into HDFC Bank
        await tester.tap(find.text('Balance Sheet'));
        await tester.pumpAndSettle();
        expect(find.text('Equity / Net Worth'), findsOneWidget);
        expect(find.text('HDFC Bank'), findsOneWidget);
        await tester.tap(find.text('HDFC Bank'));
        await tester.pumpAndSettle();
        expect(find.text('HDFC Bank'), findsWidgets);

        // Unimplemented report slug clearly identified in debug mode
        router.go('/reports/future-tax-summary');
        await tester.pumpAndSettle();
        expect(
          find.text('Report Not Implemented (future-tax-summary)'),
          findsOneWidget,
        );
      },
    );
  });
}
