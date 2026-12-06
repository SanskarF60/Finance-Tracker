import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/home/presentation/home_dashboard_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_view_model.dart';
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

  // Helper: rupees to minor units (paise)
  int inr(int rupees) => rupees * 100;

  group('Phase 3 Testing Checkpoint — Construction Hierarchy & Rollups', () {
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

    late Ledger construction;
    late Ledger siteA;
    late Ledger siteB;
    late Ledger flooring;
    late Ledger ac;
    late Ledger painting;
    late Ledger electrical;
    late Ledger otherWork;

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
        name: 'Construction Book',
        type: BookType.business,
        currencyCode: 'INR',
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      await books.save(book);

      final bank = Account(
        id: uuid.v4(),
        name: 'Business Bank',
        type: AccountType.bank,
        openingBalanceMinor: inr(2500000),
        currencyCode: 'INR',
        openingDate: monthStart,
      );
      await accounts.save(bank);

      // Exact nested ledger structure:
      // Construction — ₹20,00,000
      // ├── Site A — ₹12,00,000
      // │   ├── Flooring — ₹5,00,000
      // │   ├── AC — ₹3,00,000
      // │   ├── Painting — ₹2,00,000
      // │   ├── Electrical — ₹1,00,000
      // │   └── Other Work — ₹1,00,000
      // └── Site B — ₹8,00,000
      construction = Ledger(
        id: uuid.v4(),
        name: 'Construction',
        type: LedgerType.expense,
        icon: 'construction',
        color: 0xFF1E88E5,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      siteA = Ledger(
        id: uuid.v4(),
        name: 'Site A',
        type: LedgerType.expense,
        parentId: construction.id,
        icon: 'location_city',
        color: 0xFF3949AB,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      siteB = Ledger(
        id: uuid.v4(),
        name: 'Site B',
        type: LedgerType.expense,
        parentId: construction.id,
        icon: 'location_city',
        color: 0xFF00897B,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      flooring = Ledger(
        id: uuid.v4(),
        name: 'Flooring',
        type: LedgerType.expense,
        parentId: siteA.id,
        icon: 'layers',
        color: 0xFFE53935,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      ac = Ledger(
        id: uuid.v4(),
        name: 'AC',
        type: LedgerType.expense,
        parentId: siteA.id,
        icon: 'ac_unit',
        color: 0xFF039BE5,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      painting = Ledger(
        id: uuid.v4(),
        name: 'Painting',
        type: LedgerType.expense,
        parentId: siteA.id,
        icon: 'format_paint',
        color: 0xFFFB8C00,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      electrical = Ledger(
        id: uuid.v4(),
        name: 'Electrical',
        type: LedgerType.expense,
        parentId: siteA.id,
        icon: 'bolt',
        color: 0xFFFDD835,
        createdAt: monthStart,
        updatedAt: monthStart,
      );
      otherWork = Ledger(
        id: uuid.v4(),
        name: 'Other Work',
        type: LedgerType.expense,
        parentId: siteA.id,
        icon: 'build',
        color: 0xFF8E24AA,
        createdAt: monthStart,
        updatedAt: monthStart,
      );

      for (final l in [
        construction,
        siteA,
        siteB,
        flooring,
        ac,
        painting,
        electrical,
        otherWork,
      ]) {
        await ledgers.save(l);
      }

      // Budgets
      final budgetSpecs = <(Ledger, int)>[
        (construction, inr(2000000)),
        (siteA, inr(1200000)),
        (flooring, inr(500000)),
        (ac, inr(300000)),
        (painting, inr(200000)),
        (electrical, inr(100000)),
        (otherWork, inr(100000)),
        (siteB, inr(800000)),
      ];
      for (final (l, amount) in budgetSpecs) {
        await budgets.save(
          Budget(
            id: uuid.v4(),
            ledgerId: l.id,
            amountMinor: amount,
            periodType: BudgetPeriodType.monthly,
            startDate: monthStart,
            endDate: monthEnd,
          ),
        );
      }

      // Transactions
      final txSpecs = <(Ledger, int, String)>[
        (flooring, inr(180000), 'Marble & tiles'),
        (ac, inr(120000), 'Split AC units'),
        (painting, inr(60000), 'Interior primer & paint'),
        (electrical, inr(40000), 'Wiring & switchgear'),
        (otherWork, inr(50000), 'Misc masonry'),
        (siteB, inr(300000), 'Site B foundation'),
      ];
      for (final (l, amount, note) in txSpecs) {
        await transactions.save(
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: amount,
            currencyCode: 'INR',
            accountId: bank.id,
            ledgerId: l.id,
            transactionDate: now,
            note: note,
            createdAt: now,
            updatedAt: now,
          ),
        );
      }

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );
    });

    test(
      'produces exact Spent and Remaining across BudgetCalculator, Dashboard, and LedgerDetailViewModel',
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

        // 1. Ledger Detail rollups
        final flooringVm = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: flooring.id,
        )!;
        expect(flooringVm.rolledUpTotalMinor, inr(180000));
        expect(flooringVm.budgetStatus!.budgetAmountMinor, inr(500000));
        expect(flooringVm.budgetStatus!.actualSpentMinor, inr(180000));
        expect(flooringVm.budgetStatus!.remainingMinor, inr(320000));

        final siteAVm = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: siteA.id,
        )!;
        expect(siteAVm.rolledUpTotalMinor, inr(450000));
        expect(siteAVm.budgetStatus!.budgetAmountMinor, inr(1200000));
        expect(siteAVm.budgetStatus!.actualSpentMinor, inr(450000));
        expect(siteAVm.budgetStatus!.remainingMinor, inr(750000));

        final siteBVm = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: siteB.id,
        )!;
        expect(siteBVm.rolledUpTotalMinor, inr(300000));
        expect(siteBVm.budgetStatus!.budgetAmountMinor, inr(800000));
        expect(siteBVm.budgetStatus!.actualSpentMinor, inr(300000));
        expect(siteBVm.budgetStatus!.remainingMinor, inr(500000));

        final constructionVm = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: construction.id,
        )!;
        expect(constructionVm.rolledUpTotalMinor, inr(750000));
        expect(constructionVm.budgetStatus!.budgetAmountMinor, inr(2000000));
        expect(constructionVm.budgetStatus!.actualSpentMinor, inr(750000));
        expect(constructionVm.budgetStatus!.remainingMinor, inr(1250000));

        // 2. Dashboard consistency (no double-counting of parent + descendant budgets)
        final dashboard = HomeDashboardViewModel.compute(
          state: state,
          period: HomePeriodFilter.thisMonth(now),
        );
        expect(dashboard.periodExpenseMinor, inr(750000));
        expect(dashboard.totalAccountBalanceMinor, inr(2500000 - 750000));
        expect(
          BudgetCalculator.overallBudgetTotalMinor(
            state.budgets,
            state.ledgerTree,
          ),
          inr(2000000),
        );
        expect(
          BudgetCalculator.overallBudgetSpentMinor(
            activeBudgets: state.budgets,
            tree: state.ledgerTree,
            transactions: state.transactions,
            referenceDate: now,
          ),
          inr(750000),
        );
      },
    );

    testWidgets(
      'renders Construction and Site A rollups consistently in LedgerDetailScreen',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final router = GoRouter(
          initialLocation: '/ledgers/${construction.id}',
          routes: [
            GoRoute(
              path: '/ledgers/:id',
              builder: (context, state) =>
                  LedgerDetailScreen(ledgerId: state.pathParameters['id']!),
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

        expect(find.text('Construction'), findsWidgets);
        await tester.tap(find.text('Summary'));
        await tester.pumpAndSettle();
        expect(find.text('Site A'), findsWidgets);
        expect(find.text('Site B'), findsWidgets);
      },
    );
  });
}
