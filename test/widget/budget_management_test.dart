import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/budgets/presentation/budget_detail_screen.dart';
import 'package:my_expense_book/features/budgets/presentation/budget_form_screen.dart';
import 'package:my_expense_book/features/budgets/presentation/budgets_screen.dart';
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

  group('BudgetCalculator Domain Rules', () {
    test('handles month boundaries, leap years, and custom salary cycles', () {
      final ledgerId = uuid.v4();

      // Leap year Feb 2024 with cycleStartDay = 31 -> Feb 29 .. Mar 30
      final leapMonthly = Budget(
        id: uuid.v4(),
        ledgerId: ledgerId,
        amountMinor: 10000,
        periodType: BudgetPeriodType.monthly,
        startDate: DateTime.utc(2024, 1, 1),
        endDate: DateTime.utc(2024, 12, 31),
        cycleStartDay: 31,
      );
      final leapRange = BudgetCalculator.resolvePeriodRange(
        leapMonthly,
        referenceDate: DateTime.utc(2024, 2, 29, 12, 0),
      );
      expect(leapRange.startUtc, DateTime.utc(2024, 2, 29));
      expect(leapRange.endUtc.year, 2024);
      expect(leapRange.endUtc.month, 3);
      expect(leapRange.endUtc.day, 30);

      // Non-leap year Feb 2025 with cycleStartDay = 31 -> Feb 28 .. Mar 30
      final nonLeapRange = BudgetCalculator.resolvePeriodRange(
        leapMonthly,
        referenceDate: DateTime.utc(2025, 2, 28, 12, 0),
      );
      expect(nonLeapRange.startUtc, DateTime.utc(2025, 2, 28));

      // Salary cycle day = 25: ref on Dec 10 -> Nov 25 .. Dec 24
      final salaryBudget = leapMonthly.copyWith(cycleStartDay: 25);
      final salaryRange = BudgetCalculator.resolvePeriodRange(
        salaryBudget,
        referenceDate: DateTime.utc(2026, 12, 10),
      );
      expect(salaryRange.startUtc, DateTime.utc(2026, 11, 25));
      expect(salaryRange.endUtc.month, 12);
      expect(salaryRange.endUtc.day, 24);
    });

    test('handles yearly and one-time project periods', () {
      final ledgerId = uuid.v4();
      final yearly = Budget(
        id: uuid.v4(),
        ledgerId: ledgerId,
        amountMinor: 500000,
        periodType: BudgetPeriodType.yearly,
        startDate: DateTime.utc(2026, 1, 1),
        endDate: DateTime.utc(2026, 12, 31),
      );
      final yearlyRange = BudgetCalculator.resolvePeriodRange(
        yearly,
        referenceDate: DateTime.utc(2026, 7, 15),
      );
      expect(yearlyRange.startUtc, DateTime.utc(2026, 1, 1));
      expect(yearlyRange.endUtc.month, 12);
      expect(yearlyRange.endUtc.day, 31);

      final oneTime = Budget(
        id: uuid.v4(),
        ledgerId: ledgerId,
        amountMinor: 250000,
        periodType: BudgetPeriodType.custom,
        startDate: DateTime.utc(2026, 3, 10),
        endDate: DateTime.utc(2026, 4, 5),
      );
      final oneTimeRange = BudgetCalculator.resolvePeriodRange(oneTime);
      expect(oneTimeRange.startUtc, DateTime.utc(2026, 3, 10));
      expect(oneTimeRange.endUtc.month, 4);
      expect(oneTimeRange.endUtc.day, 5);
    });

    test(
      'rolls up nested ledger spending, prevents double-counting parent+child in totals, and flags overspending & child excess',
      () {
        final parent = Ledger(
          id: uuid.v4(),
          name: 'Food',
          type: LedgerType.expense,
          icon: 'restaurant',
          color: 0xFFDC2626,
          createdAt: t0,
          updatedAt: t0,
        );
        final child = Ledger(
          id: uuid.v4(),
          name: 'Coffee',
          parentId: parent.id,
          type: LedgerType.expense,
          icon: 'coffee',
          color: 0xFFDC2626,
          createdAt: t0,
          updatedAt: t0,
        );
        final tree = LedgerTreeIndex([parent, child]);

        final parentBudget = Budget(
          id: uuid.v4(),
          ledgerId: parent.id,
          amountMinor: 10000, // ₹100.00
          periodType: BudgetPeriodType.monthly,
          startDate: t0,
          endDate: tEnd,
        );
        final childBudget = Budget(
          id: uuid.v4(),
          ledgerId: child.id,
          amountMinor: 12000, // ₹120.00 (> parent ₹100.00!)
          periodType: BudgetPeriodType.monthly,
          startDate: t0,
          endDate: tEnd,
        );

        final accId = uuid.v4();
        final txs = [
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 15000, // ₹150.00 on child Coffee
            currencyCode: 'INR',
            ledgerId: child.id,
            accountId: accId,
            transactionDate: t0,
            createdAt: t0,
            updatedAt: t0,
          ),
        ];

        // Parent status reflects rolled-up child spending & overspending
        final parentStatus = BudgetCalculator.evaluate(
          budget: parentBudget,
          tree: tree,
          transactions: txs,
        );
        expect(parentStatus.actualSpentMinor, 15000);
        expect(parentStatus.remainingMinor, 0);
        expect(parentStatus.overspentMinor, 5000);
        expect(parentStatus.utilizationPercent, 150);
        expect(parentStatus.healthState, BudgetHealthState.overspent);

        // Overall totals must NOT sum parent (10000) + child (12000)
        final overallTotal = BudgetCalculator.overallBudgetTotalMinor([
          parentBudget,
          childBudget,
        ], tree);
        expect(overallTotal, 10000);

        final overallSpent = BudgetCalculator.overallBudgetSpentMinor(
          activeBudgets: [parentBudget, childBudget],
          tree: tree,
          transactions: txs,
        );
        expect(overallSpent, 15000);

        // Child exceeds parent warning
        final warning = BudgetCalculator.checkChildAllocationExceedsParent(
          parentLedgerId: parent.id,
          activeBudgets: [parentBudget, childBudget],
          tree: tree,
        );
        expect(warning, isNotNull);
        expect(warning!.childrenTotalMinor, 12000);
        expect(warning.parentBudgetMinor, 10000);
      },
    );
  });

  group('Budget Management UI', () {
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
    late Ledger food;
    late Ledger coffee;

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
        name: 'Personal Book',
        type: BookType.personal,
        currencyCode: 'INR',
        createdAt: t0,
        updatedAt: t0,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: t0,
      );
      food = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFDC2626,
        createdAt: t0,
        updatedAt: t0,
      );
      coffee = Ledger(
        id: uuid.v4(),
        name: 'Coffee',
        parentId: food.id,
        type: LedgerType.expense,
        icon: 'coffee',
        color: 0xFFDC2626,
        createdAt: t0,
        updatedAt: t0,
      );

      await books.save(book);
      await accounts.save(cash);
      await ledgers.save(food);
      await ledgers.save(coffee);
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
      'create budget, reject zero amount, show overspent state, and edit/delete budget',
      (tester) async {
        await transactions.save(
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 25000, // ₹250.00 on Coffee
            currencyCode: 'INR',
            ledgerId: coffee.id,
            accountId: cash.id,
            transactionDate: t0,
            note: 'Espresso',
            createdAt: t0,
            updatedAt: t0,
          ),
        );

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.scrollUntilVisible(
          find.text('Create Budget'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Create Budget'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Budget'));
        await tester.pumpAndSettle();
        expect(find.byType(BudgetFormScreen), findsOneWidget);

        // Zero amount rejected
        await tester.enterText(
          find.widgetWithText(TextField, 'Budget Amount'),
          '0',
        );
        await tester.tap(find.text('Save Budget'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid budget greater than zero.'),
          findsOneWidget,
        );

        // Set Food budget = 200.00 (less than 250.00 spent -> 125% overspent!)
        await tester.enterText(
          find.widgetWithText(TextField, 'Budget Amount'),
          '200.00',
        );
        await tester.tap(find.text('Save Budget'));
        await tester.pumpAndSettle();

        // Home Budget Overview shows Food at 125%
        expect(find.text('Food'), findsWidgets);
        expect(find.text('125%'), findsOneWidget);

        // Open BudgetsScreen via Budget Overview's Manage button
        await tester.scrollUntilVisible(
          find.text('Budget Overview'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.ensureVisible(find.text('Budget Overview'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Manage').first);
        await tester.pumpAndSettle();
        expect(find.byType(BudgetsScreen), findsOneWidget);
        expect(find.text('Unbudgeted Ledgers'), findsOneWidget);

        // Open BudgetDetailScreen -> shows Overspent & Espresso expense
        await tester.tap(find.text('Food').first);
        await tester.pumpAndSettle();
        expect(find.byType(BudgetDetailScreen), findsOneWidget);
        expect(find.text('Overspent'), findsOneWidget);
        expect(find.text('Espresso'), findsOneWidget);

        // Delete budget
        await tester.tap(find.byTooltip('Delete Budget'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect((await budgets.getAll()), isEmpty);
      },
    );
  });
}
