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
import 'package:my_expense_book/features/contacts/presentation/contact_view_model.dart';
import 'package:my_expense_book/features/contacts/presentation/contacts_screen.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 5, 10, 12);

  group('ContactTotals', () {
    test(
      'computes totalPaidMinor and totalReceivedMinor without debt logic',
      () {
        final contactId = uuid.v4();
        final otherId = uuid.v4();
        final accId = uuid.v4();
        final ledgerId = uuid.v4();

        final txs = [
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 15000,
            currencyCode: 'INR',
            accountId: accId,
            ledgerId: ledgerId,
            contactId: contactId,
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 5000,
            currencyCode: 'INR',
            accountId: accId,
            ledgerId: ledgerId,
            contactId: contactId,
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.income,
            amountMinor: 12000,
            currencyCode: 'INR',
            accountId: accId,
            ledgerId: ledgerId,
            contactId: contactId,
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.transfer,
            amountMinor: 9999,
            currencyCode: 'INR',
            accountId: accId,
            destinationAccountId: uuid.v4(),
            contactId: contactId,
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 7777,
            currencyCode: 'INR',
            accountId: accId,
            ledgerId: ledgerId,
            contactId: otherId,
            transactionDate: now,
            createdAt: now,
            updatedAt: now,
          ),
        ];

        final totals = ContactTotals.compute(
          contactId: contactId,
          transactionsDesc: txs,
        );

        expect(totals.totalPaidMinor, 20000);
        expect(totals.totalReceivedMinor, 12000);
        expect(totals.linkedTransactions.length, 4);
      },
    );
  });

  group('Contacts Management UI', () {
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
    late Ledger materials;
    late Ledger consulting;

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

      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: now,
      );
      await accounts.save(cash);

      materials = Ledger(
        id: uuid.v4(),
        name: 'Materials',
        type: LedgerType.expense,
        icon: 'build',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      consulting = Ledger(
        id: uuid.v4(),
        name: 'Consulting',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF43A047,
        createdAt: now,
        updatedAt: now,
      );
      await ledgers.save(materials);
      await ledgers.save(consulting);

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );
    });

    Widget wrapWithProviders(Widget child) {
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
        child: child,
      );
    }

    Widget buildRouterApp({String initialLocation = '/contacts'}) {
      final router = GoRouter(
        initialLocation: initialLocation,
        routes: [
          GoRoute(
            path: '/contacts',
            builder: (context, state) => const ContactsScreen(),
          ),
          GoRoute(
            path: '/contacts/:id',
            builder: (context, state) =>
                ContactDetailScreen(contactId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/activity/:id',
            builder: (context, state) => TransactionDetailScreen(
              transactionId: state.pathParameters['id']!,
            ),
          ),
        ],
      );

      return wrapWithProviders(
        MaterialApp.router(theme: AppTheme.light, routerConfig: router),
      );
    }

    testWidgets('adds, searches, edits, and archives a contact', (
      tester,
    ) async {
      await tester.pumpWidget(buildRouterApp());
      await tester.pumpAndSettle();

      // Empty state
      expect(find.text('No contacts yet'), findsOneWidget);

      // Add a vendor contact
      await tester.tap(find.text('Add Contact').first);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Apex Concrete',
      );
      await tester.tap(find.text('Person'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vendor').last);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Phone (optional)'),
        '9876543210',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Email (optional)'),
        'billing@apex.test',
      );
      await tester.ensureVisible(find.text('Save Contact'));
      await tester.tap(find.text('Save Contact'));
      await tester.pumpAndSettle();

      expect(find.text('Apex Concrete'), findsOneWidget);
      expect(find.text('9876543210 • billing@apex.test'), findsOneWidget);

      // Search filters out non-matching query
      await tester.enterText(find.byType(TextField).first, 'Nonexistent');
      await tester.pumpAndSettle();
      expect(find.text('No matching contacts'), findsOneWidget);

      await tester.tap(find.text('Clear Filters'));
      await tester.pumpAndSettle();
      expect(find.text('Apex Concrete'), findsOneWidget);

      // Open detail screen, edit name, and archive
      await tester.tap(find.text('Apex Concrete'));
      await tester.pumpAndSettle();

      expect(find.text('Total Paid'), findsOneWidget);
      expect(find.text('Total Received'), findsOneWidget);
      expect(find.textContaining('debt'), findsNothing);
      expect(find.textContaining('owed'), findsNothing);

      await tester.tap(find.byTooltip('Edit contact'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Name'),
        'Apex Concrete Ltd',
      );
      await tester.ensureVisible(find.text('Update Contact'));
      await tester.tap(find.text('Update Contact'));
      await tester.pumpAndSettle();

      expect(find.text('Apex Concrete Ltd'), findsOneWidget);

      // Archive via menu
      await tester.tap(find.byType(PopupMenuButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Archive contact'));
      await tester.pumpAndSettle();

      expect(find.text('Archived'), findsOneWidget);

      // Go back to list: hidden by default, shown when Archived filter is toggled
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('Apex Concrete Ltd'), findsNothing);

      await tester.tap(find.widgetWithText(FilterChip, 'Archived'));
      await tester.pumpAndSettle();
      expect(find.text('Apex Concrete Ltd'), findsOneWidget);
    });

    testWidgets(
      'displays linked transaction history, protects deletion, and handles missing contact references',
      (tester) async {
        final vendor = Contact(
          id: uuid.v4(),
          name: 'Metro Steel',
          type: ContactType.vendor,
          createdAt: now,
          updatedAt: now,
        );
        await contacts.save(vendor);

        final paidTx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 25000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: materials.id,
          contactId: vendor.id,
          transactionDate: now,
          note: 'Rebar purchase',
          createdAt: now,
          updatedAt: now,
        );
        final receivedTx = Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 10000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: consulting.id,
          contactId: vendor.id,
          transactionDate: now,
          note: 'Scrap refund',
          createdAt: now,
          updatedAt: now,
        );
        final missingContactTx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 4000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: materials.id,
          contactId: uuid.v4(),
          transactionDate: now,
          note: 'Orphaned contact tx',
          createdAt: now,
          updatedAt: now,
        );

        await transactions.save(paidTx);
        await transactions.save(receivedTx);
        await transactions.save(missingContactTx);

        await tester.pumpWidget(
          buildRouterApp(initialLocation: '/contacts/${vendor.id}'),
        );
        await tester.pumpAndSettle();

        expect(find.text('Linked Transactions (2)'), findsOneWidget);
        expect(find.text('Rebar purchase'), findsOneWidget);
        expect(find.text('Scrap refund'), findsOneWidget);

        // Attempt delete -> blocked because of linked transactions
        await tester.tap(find.byType(PopupMenuButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete contact'));
        await tester.pumpAndSettle();

        expect(find.text('Cannot Delete Contact'), findsOneWidget);
        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();

        // Missing contact reference on TransactionDetailScreen renders gracefully
        await tester.pumpWidget(
          buildRouterApp(initialLocation: '/activity/${missingContactTx.id}'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Unknown or deleted contact'), findsOneWidget);

        // Missing contact route renders gracefully
        await tester.pumpWidget(
          buildRouterApp(initialLocation: '/contacts/does-not-exist'),
        );
        await tester.pumpAndSettle();
        expect(find.text('Contact not found'), findsOneWidget);
      },
    );

    testWidgets('links contact during QuickEntrySheet transaction entry', (
      tester,
    ) async {
      final supplier = Contact(
        id: uuid.v4(),
        name: 'City Hardware',
        type: ContactType.merchant,
        createdAt: now,
        updatedAt: now,
      );
      await contacts.save(supplier);

      await tester.pumpWidget(
        wrapWithProviders(
          MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: ElevatedButton(
                    onPressed: () => QuickEntrySheet.show(context),
                    child: const Text('Open Quick Add'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Open Quick Add'));
      await tester.pumpAndSettle();

      // Enter amount 120 via keypad
      for (final key in ['1', '2', '0']) {
        await tester.tap(find.text(key));
        await tester.pump();
      }
      await tester.pumpAndSettle();

      // Select Materials ledger
      await tester.tap(find.text('Materials'));
      await tester.pumpAndSettle();

      // Expand Advanced Details and pick City Hardware
      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Advanced Details'));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(SingleChildScrollView).last,
        const Offset(0, -300),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('None'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('City Hardware'));
      await tester.pumpAndSettle();

      expect(find.text('City Hardware'), findsWidgets);

      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(find.byType(QuickEntrySheet), findsNothing);

      final savedTxs = await transactions.getAll();
      expect(savedTxs.length, 1);
      expect(savedTxs.first.contactId, supplier.id);
      expect(savedTxs.first.amountMinor, 12000);
    });
  });
}
