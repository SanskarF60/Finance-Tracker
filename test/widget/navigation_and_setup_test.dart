import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/state/first_launch_bootstrapper.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/activity_screen.dart';
import 'package:my_expense_book/features/home/presentation/home_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledgers_screen.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';

import '../helpers/fake_repositories.dart';

class _TestEnv {
  _TestEnv()
    : storage = InMemoryStorageService(),
      books = InMemoryFinanceBookRepository(),
      ledgers = InMemoryLedgerRepository(),
      accounts = InMemoryAccountRepository(),
      transactions = InMemoryTransactionRepository(),
      budgets = InMemoryBudgetRepository(),
      contacts = InMemoryContactRepository(),
      recurring = InMemoryRecurringRuleRepository(),
      entries = InMemoryAccountingEntryRepository(),
      settings = InMemoryAppSettingsRepository();

  final InMemoryStorageService storage;
  final InMemoryFinanceBookRepository books;
  final InMemoryLedgerRepository ledgers;
  final InMemoryAccountRepository accounts;
  final InMemoryTransactionRepository transactions;
  final InMemoryBudgetRepository budgets;
  final InMemoryContactRepository contacts;
  final InMemoryRecurringRuleRepository recurring;
  final InMemoryAccountingEntryRepository entries;
  final InMemoryAppSettingsRepository settings;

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
}

void main() {
  testWidgets(
    'first launch shows setup with INR default, creates default book/account/ledgers, and returning user goes straight to Home',
    (tester) async {
      final env = _TestEnv();

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      final books = await env.books.getAll();
      final accounts = await env.accounts.getAll();
      final ledgers = await env.ledgers.getAll();

      expect(books.length, 1);
      expect(books.first.currencyCode, 'INR');
      expect(accounts.length, 1);
      expect(accounts.first.name, 'Cash');
      expect(accounts.first.type, AccountType.cash);
      expect(ledgers.where((l) => l.type == LedgerType.expense), isNotEmpty);
      expect(ledgers.where((l) => l.type == LedgerType.income), isNotEmpty);

      // Simulated application restart with the same persisted repositories
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );

  testWidgets(
    'auto-initializes default INR book and opens Home without setup screen',
    (tester) async {
      final env = _TestEnv();

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      expect(find.byType(HomeScreen), findsOneWidget);
      final books = await env.books.getAll();
      expect(books.length, 1);
      expect(books.first.currencyCode, 'INR');
    },
  );

  test('repeated first-launch initialization is idempotent', () async {
    final env = _TestEnv();
    final container = ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWithValue(env.storage),
        financeBookRepositoryProvider.overrideWithValue(env.books),
        ledgerRepositoryProvider.overrideWithValue(env.ledgers),
        accountRepositoryProvider.overrideWithValue(env.accounts),
        transactionRepositoryProvider.overrideWithValue(env.transactions),
        budgetRepositoryProvider.overrideWithValue(env.budgets),
        contactRepositoryProvider.overrideWithValue(env.contacts),
        recurringRuleRepositoryProvider.overrideWithValue(env.recurring),
        accountingEntryRepositoryProvider.overrideWithValue(env.entries),
        appSettingsRepositoryProvider.overrideWithValue(env.settings),
      ],
    );
    addTearDown(container.dispose);

    final bootstrapper = container.read(firstLaunchBootstrapperProvider);
    await bootstrapper.ensureInitialized(currencyCode: 'INR');
    await bootstrapper.ensureInitialized(currencyCode: 'USD');

    expect((await env.books.getAll()).length, 1);
    expect((await env.accounts.getAll()).length, 1);
    expect((await env.books.getAll()).first.currencyCode, 'INR');
  });

  testWidgets(
    '5 bottom destinations work, Add opens modal sheet without replacing tab, and Settings back navigation works',
    (tester) async {
      final env = _TestEnv();

      await tester.pumpWidget(env.buildApp());
      await tester.pumpAndSettle();

      // Verify all 5 bottom navigation labels
      expect(find.text('Home'), findsOneWidget);
      expect(find.text('Activity'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
      expect(find.text('Ledgers'), findsOneWidget);
      expect(find.text('Reports'), findsOneWidget);

      // Switch to Activity tab
      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();
      expect(find.byType(ActivityScreen), findsOneWidget);

      // Tap Add -> opens modal QuickEntrySheet without leaving Activity
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickEntrySheet), findsOneWidget);

      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.byType(QuickEntrySheet), findsNothing);
      expect(find.byType(ActivityScreen), findsOneWidget);

      // Switch to Ledgers and Reports
      await tester.tap(find.text('Ledgers'));
      await tester.pumpAndSettle();
      expect(find.byType(LedgersScreen), findsOneWidget);

      await tester.tap(find.text('Reports'));
      await tester.pumpAndSettle();
      expect(find.text('Understand where your money goes.'), findsOneWidget);

      // Open Settings and pop back to Reports
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsNothing);
      expect(find.text('Understand where your money goes.'), findsOneWidget);

      // System back from non-Home tab returns to Home
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        0,
      );
    },
  );
}
