import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final monthStart = DateTime.utc(now.year, now.month, 1);
  final monthEnd = DateTime.utc(
    now.year,
    now.month,
    BudgetCalculator.daysInMonth(now.year, now.month),
  );
  final twoMonthsAgo = DateTime.utc(now.year, now.month - 2, 10);

  group('Part 20 — Budget vs Actual & Monthly Comparison Calculators', () {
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

    late Ledger opsParent;
    late Ledger travelChild;
    late Ledger projectLedger;
    late Ledger unbudgetedLedger;
    late Ledger incomeLedger;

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
        name: 'Company Book',
        type: BookType.business,
        currencyCode: 'INR',
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      await books.save(book);

      final bank = Account(
        id: uuid.v4(),
        name: 'Bank',
        type: AccountType.bank,
        openingBalanceMinor: 1000000,
        currencyCode: 'INR',
        openingDate: twoMonthsAgo,
      );
      await accounts.save(bank);

      opsParent = Ledger(
        id: uuid.v4(),
        name: 'Operations',
        type: LedgerType.expense,
        icon: 'work',
        color: 0xFF1E88E5,
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      travelChild = Ledger(
        id: uuid.v4(),
        name: 'Travel',
        type: LedgerType.expense,
        parentId: opsParent.id,
        icon: 'flight',
        color: 0xFFE53935,
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      projectLedger = Ledger(
        id: uuid.v4(),
        name: 'Warehouse Build',
        type: LedgerType.expense,
        icon: 'construction',
        color: 0xFF8E24AA,
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      unbudgetedLedger = Ledger(
        id: uuid.v4(),
        name: 'Misc Fees',
        type: LedgerType.expense,
        icon: 'receipt',
        color: 0xFFFB8C00,
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      incomeLedger = Ledger(
        id: uuid.v4(),
        name: 'Revenue',
        type: LedgerType.income,
        icon: 'attach_money',
        color: 0xFF43A047,
        createdAt: twoMonthsAgo,
        updatedAt: twoMonthsAgo,
      );
      for (final l in [
        opsParent,
        travelChild,
        projectLedger,
        unbudgetedLedger,
        incomeLedger,
      ]) {
        await ledgers.save(l);
      }

      // Comparable monthly budgets (nested parent 20000 + child 8000)
      await budgets.save(
        Budget(
          id: uuid.v4(),
          ledgerId: opsParent.id,
          amountMinor: 20000,
          periodType: BudgetPeriodType.monthly,
          startDate: monthStart,
          endDate: monthEnd,
        ),
      );
      await budgets.save(
        Budget(
          id: uuid.v4(),
          ledgerId: travelChild.id,
          amountMinor: 8000,
          periodType: BudgetPeriodType.monthly,
          startDate: monthStart,
          endDate: monthEnd,
        ),
      );

      // Unrelated lifetime/custom project budget (500000) — must NOT mix with monthly!
      await budgets.save(
        Budget(
          id: uuid.v4(),
          ledgerId: projectLedger.id,
          amountMinor: 500000,
          periodType: BudgetPeriodType.custom,
          startDate: DateTime.utc(now.year, 1, 1),
          endDate: DateTime.utc(now.year, 12, 31),
        ),
      );

      // Overspend Travel child: 12000 spent vs 8000 budget (150% -> overspent by 4000)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 12000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: travelChild.id,
          transactionDate: now,
          note: 'Flights',
          createdAt: now,
          updatedAt: now,
        ),
      );
      // Unbudgeted spending on Misc Fees: 2500
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 2500,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: unbudgetedLedger.id,
          transactionDate: now,
          note: 'Bank fee',
          createdAt: now,
          updatedAt: now,
        ),
      );
      // Income this month (50000), last month is MISSING (0), 2 months ago (20000)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 50000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: incomeLedger.id,
          transactionDate: now,
          note: 'This month sales',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 20000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: incomeLedger.id,
          transactionDate: twoMonthsAgo,
          note: 'Older sales',
          createdAt: twoMonthsAgo,
          updatedAt: twoMonthsAgo,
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

    List<dynamic> overrides() => [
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
    ];

    test(
      'isolates comparable budget periods, detects overspending & unbudgeted spending, and handles zero previous months safely',
      () async {
        final container = ProviderContainer(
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
        );
        addTearDown(container.dispose);

        final state = await container.read(financeStateProvider.future);
        final balances = container.read(accountBalancesProvider);
        final input = ReportCalculationInput(
          accounts: state.accounts,
          ledgers: state.ledgers,
          ledgerTree: state.ledgerTree,
          transactions: state.transactions,
          transactionIndex: state.transactionIndex,
          budgets: state.budgets,
          contacts: state.contacts,
          dateRange: ReportDateRange.thisMonth(now),
          accountBalances: balances,
        );

        // 1. Monthly budgets only (does NOT include 500000 custom project budget)
        final monthlyReport = const BudgetVsActualReportCalculator(
          periodType: BudgetPeriodType.monthly,
        ).calculate(input);
        expect(monthlyReport.overallBudgetMinor, 20000);
        expect(monthlyReport.overallSpentMinor, 12000);
        expect(monthlyReport.overallUtilizationPercent, 60);
        expect(monthlyReport.mainLedgerRows.single.ledgerId, opsParent.id);
        expect(monthlyReport.subLedgerRows.single.ledgerId, travelChild.id);
        expect(monthlyReport.subLedgerRows.single.status.overspentMinor, 4000);
        expect(
          monthlyReport.subLedgerRows.single.status.utilizationPercent,
          150,
        );
        expect(
          monthlyReport.subLedgerRows.single.status.healthState,
          BudgetHealthState.overspent,
        );
        // Misc Fees (unbudgeted in monthly) appears in unbudgetedLedgers
        expect(
          monthlyReport.unbudgetedLedgers.any(
            (u) => u.ledgerId == unbudgetedLedger.id && u.spentMinor == 2500,
          ),
          isTrue,
        );

        // 2. Custom project budgets isolated
        final customReport = const BudgetVsActualReportCalculator(
          periodType: BudgetPeriodType.custom,
        ).calculate(input);
        expect(customReport.overallBudgetMinor, 500000);
        expect(customReport.overallSpentMinor, 0);

        // 3. Monthly Comparison: missing previous month -> zero income/expense, null % (no division by zero)
        final monthlyComp = const MonthlyComparisonReportCalculator(
          monthCount: 3,
        ).calculate(input);
        expect(monthlyComp.months.length, 3);
        expect(monthlyComp.months[0].incomeMinor, 50000);
        expect(monthlyComp.months[0].expenseMinor, 14500); // 12000 + 2500
        expect(monthlyComp.months[1].incomeMinor, 0); // missing month
        expect(monthlyComp.months[1].expenseMinor, 0);
        // Previous month net is 0 -> netChangePercent MUST be null (no Infinity/NaN)
        expect(monthlyComp.months[0].netChangePercent, isNull);
        expect(monthlyComp.months[1].incomeDeltaMinor, -20000);
        expect(
          monthlyComp.months[1].incomeChangePercent,
          closeTo(-100.0, 0.01),
        );

        // Category comparison handles 0 previous month safely
        final travelComp = monthlyComp.categoryComparisons.firstWhere(
          (c) => c.ledgerId == travelChild.id,
        );
        expect(travelComp.currentMinor, 12000);
        expect(travelComp.previousMinor, 0);
        expect(travelComp.changePercent, isNull);
      },
    );

    testWidgets(
      'renders Budget vs Actual Main/Sub-Ledger views and Monthly Comparison tables',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final router = GoRouter(
          initialLocation: '/reports/budget-vs-actual',
          routes: [
            GoRoute(
              path: '/reports/:slug',
              builder: (context, state) =>
                  ReportDetailScreen(reportSlug: state.pathParameters['slug']!),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Overall Monthly Utilization'), findsOneWidget);
        expect(find.text('Operations'), findsOneWidget);
        expect(find.text('Unbudgeted Spending'), findsOneWidget);
        expect(find.text('Misc Fees'), findsOneWidget);

        // Switch to Sub-Ledgers view -> shows overspent Travel
        await tester.tap(find.text('Sub-Ledgers'));
        await tester.pumpAndSettle();
        expect(find.text('Travel'), findsOneWidget);
        expect(find.text('150%'), findsOneWidget);

        // Switch to One-Time / Custom and Main Ledgers -> shows Warehouse Build
        await tester.tap(find.text('One-Time / Custom'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Main Ledgers'));
        await tester.pumpAndSettle();
        expect(find.text('Warehouse Build'), findsOneWidget);

        // Navigate to Monthly Comparison
        router.go('/reports/monthly-comparison');
        await tester.pumpAndSettle();
        expect(find.text('6-Month Income vs Expense'), findsOneWidget);
        expect(find.text('MoM %'), findsOneWidget);
        expect(find.text('—'), findsWidgets);
        expect(find.text('Travel'), findsOneWidget);
      },
    );
  });
}
