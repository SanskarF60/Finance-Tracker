import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_detail_screen.dart';
import 'package:my_expense_book/features/search/presentation/global_search_engine.dart';
import 'package:my_expense_book/features/search/presentation/global_search_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 6, 15, 12);

  group('GlobalSearchIndex Unit & Performance', () {
    FinanceState buildState({
      required List<Account> accounts,
      required List<Ledger> ledgers,
      required List<Transaction> transactions,
      List<Contact> contacts = const [],
      List<Budget> budgets = const [],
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
      'handles empty query, case-insensitive matching, special chars, and archived entities',
      () {
        final acc = Account(
          id: uuid.v4(),
          name: 'HDFC Bank (Main)',
          type: AccountType.bank,
          openingBalanceMinor: 100000,
          currencyCode: 'INR',
          openingDate: now,
          isArchived: true,
        );
        final ledger = Ledger(
          id: uuid.v4(),
          name: 'Utilities & Bills [2026]',
          type: LedgerType.expense,
          icon: 'bolt',
          color: 0xFFE53935,
          isArchived: true,
          createdAt: now,
          updatedAt: now,
        );
        final contact = Contact(
          id: uuid.v4(),
          name: 'A+ Supplies (100%)',
          type: ContactType.vendor,
          isArchived: true,
          createdAt: now,
          updatedAt: now,
        );
        final budget = Budget(
          id: uuid.v4(),
          ledgerId: ledger.id,
          amountMinor: 25000,
          periodType: BudgetPeriodType.monthly,
          startDate: DateTime.utc(2026, 6, 1),
          endDate: DateTime.utc(2026, 6, 30),
        );
        final tx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 12500,
          currencyCode: 'INR',
          accountId: acc.id,
          ledgerId: ledger.id,
          contactId: contact.id,
          transactionDate: now,
          note: r'Paid $125.00 (50% advance) *urgent*?',
          createdAt: now,
          updatedAt: now,
        );

        final index = GlobalSearchIndex(
          buildState(
            accounts: [acc],
            ledgers: [ledger],
            transactions: [tx],
            contacts: [contact],
            budgets: [budget],
          ),
        );

        // Empty query & no filters -> empty
        expect(index.search(const GlobalSearchFilter()).isEmpty, isTrue);

        // Special characters in transaction note
        final specialRes = index.search(
          const GlobalSearchFilter(query: r'$125.00 (50% advance) *URGENT*?'),
        );
        expect(specialRes.transactions.length, 1);

        // Archived contact with special chars
        final contactRes = index.search(
          const GlobalSearchFilter(query: 'a+ supplies (100%)'),
        );
        expect(contactRes.contacts.length, 1);
        expect(contactRes.contacts.first.isArchived, isTrue);

        // Archived ledger & linked budget
        final ledgerRes = index.search(
          const GlobalSearchFilter(query: 'utilities & bills [2026]'),
        );
        expect(ledgerRes.ledgers.length, 1);
        expect(ledgerRes.budgets.length, 1);

        // Archived account
        final accRes = index.search(
          const GlobalSearchFilter(query: 'hdfc bank (main)'),
        );
        expect(accRes.accounts.length, 1);
      },
    );

    test('applies combined filters and sorts by date and amount', () {
      final acc1 = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: now,
      );
      final acc2 = Account(
        id: uuid.v4(),
        name: 'Card',
        type: AccountType.card,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: now,
      );
      final parentLedger = Ledger(
        id: uuid.v4(),
        name: 'Project Alpha',
        type: LedgerType.expense,
        icon: 'work',
        color: 0xFF1E88E5,
        createdAt: now,
        updatedAt: now,
      );
      final childLedger = Ledger(
        id: uuid.v4(),
        name: 'Materials',
        type: LedgerType.expense,
        parentId: parentLedger.id,
        icon: 'build',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      final incomeLedger = Ledger(
        id: uuid.v4(),
        name: 'Sales',
        type: LedgerType.income,
        icon: 'attach_money',
        color: 0xFF43A047,
        createdAt: now,
        updatedAt: now,
      );

      final txSmall = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 2000,
        currencyCode: 'INR',
        accountId: acc1.id,
        ledgerId: childLedger.id,
        transactionDate: DateTime.utc(2026, 6, 5),
        note: 'Bolt pack',
        createdAt: now,
        updatedAt: now,
      );
      final txLarge = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 8000,
        currencyCode: 'INR',
        accountId: acc1.id,
        ledgerId: childLedger.id,
        transactionDate: DateTime.utc(2026, 6, 10),
        note: 'Steel rod',
        createdAt: now,
        updatedAt: now,
      );
      final txWrongAccount = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 5000,
        currencyCode: 'INR',
        accountId: acc2.id,
        ledgerId: childLedger.id,
        transactionDate: DateTime.utc(2026, 6, 8),
        note: 'Card expense',
        createdAt: now,
        updatedAt: now,
      );
      final txWrongType = Transaction(
        id: uuid.v4(),
        type: TransactionType.income,
        amountMinor: 5000,
        currencyCode: 'INR',
        accountId: acc1.id,
        ledgerId: incomeLedger.id,
        transactionDate: DateTime.utc(2026, 6, 9),
        note: 'Client payment',
        createdAt: now,
        updatedAt: now,
      );

      final index = GlobalSearchIndex(
        buildState(
          accounts: [acc1, acc2],
          ledgers: [parentLedger, childLedger, incomeLedger],
          transactions: [txSmall, txLarge, txWrongAccount, txWrongType],
        ),
      );

      final filtered = index.search(
        GlobalSearchFilter(
          startDate: DateTime.utc(2026, 6, 1),
          endDate: DateTime.utc(2026, 6, 30),
          minAmountMinor: 1500,
          maxAmountMinor: 9000,
          transactionType: TransactionType.expense,
          accountId: acc1.id,
          ledgerId: parentLedger.id, // subtree matches childLedger!
          sort: GlobalSearchSort.amountDesc,
        ),
      );

      expect(filtered.transactions.map((t) => t.id).toList(), [
        txLarge.id,
        txSmall.id,
      ]);

      final sortedAsc = index.search(
        GlobalSearchFilter(
          accountId: acc1.id,
          transactionType: TransactionType.expense,
          sort: GlobalSearchSort.dateAsc,
        ),
      );
      expect(sortedAsc.transactions.map((t) => t.id).toList(), [
        txSmall.id,
        txLarge.id,
      ]);
    });

    test('handles large datasets (5,000 transactions) quickly', () {
      final acc = Account(
        id: uuid.v4(),
        name: 'Main Bank',
        type: AccountType.bank,
        openingBalanceMinor: 1000000,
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

      final txs = List.generate(5000, (i) {
        return Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 100 + i,
          currencyCode: 'INR',
          accountId: acc.id,
          ledgerId: ledger.id,
          transactionDate: DateTime.utc(2026, 1, 1).add(Duration(hours: i)),
          note: i == 4321 ? 'Special needle item' : 'Bulk item #$i',
          createdAt: now,
          updatedAt: now,
        );
      });

      final sw = Stopwatch()..start();
      final index = GlobalSearchIndex(
        buildState(accounts: [acc], ledgers: [ledger], transactions: txs),
      );
      final res = index.search(const GlobalSearchFilter(query: 'needle'));
      sw.stop();

      expect(res.transactions.length, 1);
      expect(sw.elapsedMilliseconds, lessThan(1000));
    });
  });

  group('GlobalSearchScreen UI & Navigation', () {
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
    late Contact vendor;
    late Transaction tx;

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

      final cash = Account(
        id: uuid.v4(),
        name: 'Petty Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: now,
      );
      await accounts.save(cash);

      final supplies = Ledger(
        id: uuid.v4(),
        name: 'Supplies',
        type: LedgerType.expense,
        icon: 'build',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      await ledgers.save(supplies);

      vendor = Contact(
        id: uuid.v4(),
        name: 'Apex Builders',
        type: ContactType.vendor,
        createdAt: now,
        updatedAt: now,
      );
      await contacts.save(vendor);

      tx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 15000,
        currencyCode: 'INR',
        accountId: cash.id,
        ledgerId: supplies.id,
        contactId: vendor.id,
        transactionDate: now,
        note: 'Cement bags from Apex',
        createdAt: now,
        updatedAt: now,
      );
      await transactions.save(tx);

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          recentSearches: const ['Old query'],
          updatedAt: now,
        ),
      );
    });

    testWidgets(
      'displays recent searches, clears history, debounces search, and navigates to result',
      (tester) async {
        final router = GoRouter(
          initialLocation: '/search',
          routes: [
            GoRoute(
              path: '/search',
              builder: (context, state) => const GlobalSearchScreen(),
            ),
            GoRoute(
              path: '/activity/:id',
              builder: (context, state) => TransactionDetailScreen(
                transactionId: state.pathParameters['id']!,
              ),
            ),
            GoRoute(
              path: '/contacts/:id',
              builder: (context, state) =>
                  ContactDetailScreen(contactId: state.pathParameters['id']!),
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

        // Recent searches shown on empty query
        expect(find.text('Recent Searches'), findsOneWidget);
        expect(find.text('Old query'), findsOneWidget);

        // Clear search history
        await tester.tap(find.text('Clear History'));
        await tester.pumpAndSettle();
        expect(find.text('Old query'), findsNothing);
        expect(find.text('Search everything locally'), findsOneWidget);

        // Enter search query and wait for 220ms debounce
        await tester.enterText(find.byType(TextField), 'Apex');
        await tester.pump(const Duration(milliseconds: 260));
        await tester.pumpAndSettle();

        expect(find.text('Transactions (1)'), findsOneWidget);
        expect(find.text('Contacts (1)'), findsOneWidget);
        expect(find.text('Cement bags from Apex'), findsOneWidget);
        expect(find.text('Apex Builders'), findsOneWidget);

        // Tap contact result -> navigates to ContactDetailScreen
        await tester.tap(find.text('Apex Builders'));
        await tester.pumpAndSettle();
        expect(find.text('Total Paid'), findsOneWidget);

        // Query was recorded into recent searches
        final updatedSettings = await settings.get();
        expect(updatedSettings.recentSearches, contains('Apex'));
      },
    );
  });
}
