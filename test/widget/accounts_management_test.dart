import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounts/presentation/account_detail_screen.dart';
import 'package:my_expense_book/features/accounts/presentation/accounts_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 10, 0);

  group('MoneyInputParser', () {
    test(
      'parses positive, negative, and decimal strings into integer minor units',
      () {
        expect(MoneyInputParser.tryParseMinor('0'), 0);
        expect(MoneyInputParser.tryParseMinor('125.50'), 12550);
        expect(MoneyInputParser.tryParseMinor('-40.25'), -4025);
        expect(MoneyInputParser.tryParseMinor('1,234.5'), 123450);
        expect(MoneyInputParser.tryParseMinor('12.345'), isNull);
        expect(MoneyInputParser.tryParseMinor('abc'), isNull);
        expect(MoneyInputParser.tryParseMinor(''), isNull);
        expect(MoneyInputParser.formatEditable(-4025), '-40.25');
      },
    );
  });

  group('Account Management UI & Rules', () {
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
      await books.save(book);
      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: t0,
        ),
      );
    });

    Widget buildApp({ProviderContainer? container}) {
      final overrides = [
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
      return ProviderScope(
        overrides: overrides,
        child: const MyExpenseBookApp(),
      );
    }

    testWidgets(
      'empty state, account creation with negative & positive opening balances (not income), edit, and archive',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Total Account Balance'));
        await tester.pumpAndSettle();

        expect(find.byType(AccountsScreen), findsOneWidget);
        expect(find.text('No Accounts Yet'), findsOneWidget);

        // Create an Asset account (Bank, +1000.00)
        await tester.tap(find.text('Add Account'));
        await tester.pumpAndSettle();

        // Validation check: empty name
        await tester.tap(find.text('Save Account'));
        await tester.pumpAndSettle();
        expect(find.text('Account name is required.'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Account Name'),
          'HDFC Bank',
        );
        await tester.tap(find.text('Account Type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bank'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Opening Balance'),
          '1000.00',
        );
        await tester.tap(find.text('Save Account'));
        await tester.pumpAndSettle();

        expect(find.text('HDFC Bank'), findsOneWidget);
        expect(find.text('Asset Accounts'), findsOneWidget);

        // Create a Liability account (Credit Card, -250.00)
        await tester.tap(find.byTooltip('Add Account'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Account Name'),
          'Visa Card',
        );
        await tester.tap(find.text('Account Type'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Credit Card'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Opening Balance'),
          '-250.00',
        );
        await tester.tap(find.text('Save Account'));
        await tester.pumpAndSettle();

        expect(find.text('Visa Card'), findsOneWidget);
        expect(find.text('Liability Accounts'), findsOneWidget);

        // Opening balances must not count as income
        final container = ProviderScope.containerOf(
          tester.element(find.byType(AccountsScreen)),
        );
        expect(container.read(totalIncomeProvider), 0);

        // Open Visa Card detail -> edit & archive
        await tester.tap(find.text('Visa Card'));
        await tester.pumpAndSettle();
        expect(find.byType(AccountDetailScreen), findsOneWidget);
        expect(find.text('Liability'), findsOneWidget);

        await tester.tap(find.byTooltip('Edit Account'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Account Name'),
          'Visa Platinum',
        );
        await tester.tap(find.text('Update Account'));
        await tester.pumpAndSettle();
        expect(find.text('Visa Platinum'), findsOneWidget);

        // Archive
        await tester.tap(find.byTooltip('Archive Account'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Archive'));
        await tester.pumpAndSettle();
        expect(find.text('Archived Account'), findsOneWidget);

        // Go back to AccountsScreen: Visa Platinum is hidden until Show Archived toggled
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.text('Visa Platinum'), findsNothing);
        expect(find.text('Show Archived (1)'), findsOneWidget);

        await tester.tap(find.text('Show Archived (1)'));
        await tester.pumpAndSettle();
        expect(find.text('Visa Platinum'), findsOneWidget);
      },
    );

    testWidgets(
      'shows derived balance, transaction history, and prevents deletion when referenced by transactions',
      (tester) async {
        final cash = Account(
          id: uuid.v4(),
          name: 'Cash',
          type: AccountType.cash,
          openingBalanceMinor: 50000, // 500.00
          currencyCode: 'INR',
          openingDate: t0,
        );
        final unused = Account(
          id: uuid.v4(),
          name: 'Unused Wallet',
          type: AccountType.wallet,
          openingBalanceMinor: 0,
          currencyCode: 'INR',
          openingDate: t0,
        );
        final food = Ledger(
          id: uuid.v4(),
          name: 'Food',
          type: LedgerType.expense,
          icon: 'restaurant',
          color: 0xFFDC2626,
          createdAt: t0,
          updatedAt: t0,
        );
        final tx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 12000, // 120.00
          currencyCode: 'INR',
          ledgerId: food.id,
          accountId: cash.id,
          transactionDate: t0,
          note: 'Dinner',
          createdAt: t0,
          updatedAt: t0,
        );

        await accounts.save(cash);
        await accounts.save(unused);
        await ledgers.save(food);
        await transactions.save(tx);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Total Account Balance'));
        await tester.pumpAndSettle();

        // Derived balance for Cash: 500.00 - 120.00 = 380.00 (in Assets card & Cash row)
        expect(find.text('₹380.00'), findsNWidgets(2));

        await tester.tap(find.text('Cash').first);
        await tester.pumpAndSettle();
        expect(find.text('Dinner'), findsOneWidget);

        // Attempt to delete Cash -> blocked because it has transactions
        await tester.tap(find.byTooltip('Delete Account'));
        await tester.pumpAndSettle();
        expect(find.text('Cannot Delete Account'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Go back and delete Unused Wallet -> allowed
        await tester.pageBack();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Unused Wallet'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete Account'));
        await tester.pumpAndSettle();
        expect(find.text('Delete Account?'), findsOneWidget);
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.text('Delete Account?'), findsNothing);
        expect(find.text('Account Not Found'), findsNothing);
        expect(find.byType(AccountDetailScreen), findsNothing);
        expect(find.byType(AccountsScreen), findsOneWidget);
        expect(find.text('Unused Wallet'), findsNothing);
      },
    );
  });
}
