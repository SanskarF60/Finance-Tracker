import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounts/presentation/accounts_screen.dart';
import 'package:my_expense_book/features/activity/presentation/activity_screen.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/home/presentation/home_dashboard_view_model.dart';
import 'package:my_expense_book/features/home/presentation/home_screen.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final thisMonthDay = DateTime.utc(now.year, now.month, 5, 10, 0);
  final lastMonthDay = now.month == 1
      ? DateTime.utc(now.year - 1, 12, 10, 10, 0)
      : DateTime.utc(now.year, now.month - 1, 10, 10, 0);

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
  late Account bank;
  late Ledger food;
  late Ledger salary;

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
      createdAt: lastMonthDay,
      updatedAt: lastMonthDay,
    );
    cash = Account(
      id: uuid.v4(),
      name: 'Cash',
      type: AccountType.cash,
      openingBalanceMinor: 50000, // ₹500.00
      currencyCode: 'INR',
      openingDate: lastMonthDay,
    );
    bank = Account(
      id: uuid.v4(),
      name: 'Bank',
      type: AccountType.bank,
      openingBalanceMinor: 100000, // ₹1,000.00
      currencyCode: 'INR',
      openingDate: lastMonthDay,
    );
    food = Ledger(
      id: uuid.v4(),
      name: 'Food',
      type: LedgerType.expense,
      icon: 'restaurant',
      color: 0xFFDC2626,
      createdAt: lastMonthDay,
      updatedAt: lastMonthDay,
    );
    salary = Ledger(
      id: uuid.v4(),
      name: 'Salary',
      type: LedgerType.income,
      icon: 'work',
      color: 0xFF15803D,
      createdAt: lastMonthDay,
      updatedAt: lastMonthDay,
    );

    await books.save(book);
    await accounts.save(cash);
    await accounts.save(bank);
    await ledgers.save(food);
    await ledgers.save(salary);
    await settings.save(
      AppSettings(
        activeBookId: book.id,
        defaultCurrencyCode: 'INR',
        updatedAt: lastMonthDay,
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
    'empty state for new users and quick add expense updates dashboard',
    (tester) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      // Total account balance = 500 + 1000 = 1500.00 (opening balances, not income)
      expect(find.text('₹1,500.00'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('No Budgets Configured'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No Budgets Configured'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('No Transactions Yet'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('No Transactions Yet'), findsOneWidget);

      // Quick add expense via Home action
      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add Expense'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickEntrySheet), findsOneWidget);

      await tester.tap(find.text('2'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      await tester.drag(find.byType(ListView), const Offset(0, 1200));
      await tester.pumpAndSettle();

      // Dashboard refreshes immediately: Total balance 1,300.00, Expense 200.00
      expect(find.text('₹1,300.00'), findsOneWidget);
      expect(find.text('₹200.00'), findsOneWidget);
    },
  );

  testWidgets(
    'distinguishes total balance from period cash flow, supports period filter, transfers, hide amounts, and navigation',
    (tester) async {
      // Last month income: +₹400.00 to Bank
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 40000,
          currencyCode: 'INR',
          ledgerId: salary.id,
          accountId: bank.id,
          transactionDate: lastMonthDay,
          note: 'Last month bonus',
          createdAt: lastMonthDay,
          updatedAt: lastMonthDay,
        ),
      );
      // This month expense: -₹150.00 from Cash
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 15000,
          currencyCode: 'INR',
          ledgerId: food.id,
          accountId: cash.id,
          transactionDate: thisMonthDay,
          note: 'This month dinner',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // This month transfer: ₹100.00 Bank -> Cash (must not affect income/expense)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 10000,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: cash.id,
          transactionDate: thisMonthDay,
          note: 'ATM withdrawal',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Total Account Balance = 500 + 1000 + 400 - 150 = ₹1,750.00
      expect(find.text('₹1,750.00'), findsOneWidget);
      // This Month: Income = ₹0.00, Expense = ₹150.00, Net = -₹150.00
      expect(find.text('-₹150.00'), findsOneWidget);

      // Switch period to Last Month -> Income = ₹400.00, Total Balance still ₹1,750.00
      final thisMonthLabel = HomePeriodFilter.thisMonth().label;
      await tester.tap(find.text(thisMonthLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Last Month'));
      await tester.pumpAndSettle();

      expect(find.text('₹1,750.00'), findsOneWidget);
      expect(find.text('₹400.00'), findsWidgets);

      // Hide amounts toggle
      await tester.tap(find.byTooltip('Hide amounts'));
      await tester.pumpAndSettle();
      expect(find.text('₹1,750.00'), findsNothing);
      expect(find.text('••••••'), findsWidgets);

      await tester.tap(find.byTooltip('Show amounts'));
      await tester.pumpAndSettle();
      expect(find.text('₹1,750.00'), findsOneWidget);

      // Navigate to recent transaction detail
      await tester.scrollUntilVisible(
        find.text('This month dinner'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('This month dinner'));
      await tester.pumpAndSettle();
      expect(find.byType(TransactionDetailScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();

      // Navigate to Activity via See All
      await tester.scrollUntilVisible(
        find.text('See All'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('See All'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);

      // Return to Home and tap Total Account Balance -> AccountsScreen
      await tester.tap(find.text('Home'));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(ListView), const Offset(0, 1000));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Total Account Balance'));
      await tester.pumpAndSettle();
      expect(find.byType(AccountsScreen), findsOneWidget);
    },
  );
}
