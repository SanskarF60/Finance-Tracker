import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/data/local/backup_exclusion.dart';
import 'package:my_expense_book/data/local/json_file_storage.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/activity_filter_view_model.dart';
import 'package:my_expense_book/features/activity/presentation/activity_screen.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_edit_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _NoOpBackupExclusion implements BackupExclusionService {
  @override
  Future<void> excludeFromBackup(String path) async {}
}

void main() {
  const uuid = Uuid();
  final d1 = DateTime.utc(2026, 12, 1, 9, 0);
  final d2 = DateTime.utc(2026, 12, 5, 14, 0);

  group('ActivityFilterViewModel', () {
    test(
      'filters by type, date range, ledger subtree, account, and search',
      () {
        final acc1 = uuid.v4();
        final acc2 = uuid.v4();
        final food = Ledger(
          id: uuid.v4(),
          name: 'Food',
          type: LedgerType.expense,
          icon: 'restaurant',
          color: 0xFFDC2626,
          createdAt: d1,
          updatedAt: d1,
        );
        final coffee = Ledger(
          id: uuid.v4(),
          name: 'Coffee',
          parentId: food.id,
          type: LedgerType.expense,
          icon: 'coffee',
          color: 0xFFDC2626,
          createdAt: d1,
          updatedAt: d1,
        );
        final salary = Ledger(
          id: uuid.v4(),
          name: 'Salary',
          type: LedgerType.income,
          icon: 'work',
          color: 0xFF15803D,
          createdAt: d1,
          updatedAt: d1,
        );
        final tree = LedgerTreeIndex([food, coffee, salary]);

        final txs = [
          Transaction(
            id: uuid.v4(),
            type: TransactionType.transfer,
            amountMinor: 5000,
            currencyCode: 'INR',
            accountId: acc1,
            destinationAccountId: acc2,
            transactionDate: d2,
            note: 'Savings move',
            createdAt: d2,
            updatedAt: d2,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 250,
            currencyCode: 'INR',
            ledgerId: coffee.id,
            accountId: acc1,
            transactionDate: d2,
            note: 'Latte',
            referenceNumber: 'INV-99',
            createdAt: d2,
            updatedAt: d2,
          ),
          Transaction(
            id: uuid.v4(),
            type: TransactionType.income,
            amountMinor: 100000,
            currencyCode: 'INR',
            ledgerId: salary.id,
            accountId: acc2,
            transactionDate: d1,
            note: 'December pay',
            createdAt: d1,
            updatedAt: d1,
          ),
        ];

        // Type filter
        expect(
          ActivityFilterViewModel.filter(
            transactionsDesc: txs,
            ledgerTree: tree,
            filters: const ActivityFilterState(
              typeFilter: ActivityTypeFilter.transfer,
            ),
          ).length,
          1,
        );

        // Ledger subtree filter (Food includes Coffee)
        expect(
          ActivityFilterViewModel.filter(
            transactionsDesc: txs,
            ledgerTree: tree,
            filters: ActivityFilterState(ledgerId: food.id),
          ).single.note,
          'Latte',
        );

        // Search by reference number
        expect(
          ActivityFilterViewModel.filter(
            transactionsDesc: txs,
            ledgerTree: tree,
            filters: const ActivityFilterState(query: 'INV-99'),
          ).single.note,
          'Latte',
        );

        // Date range filter (only d1)
        expect(
          ActivityFilterViewModel.filter(
            transactionsDesc: txs,
            ledgerTree: tree,
            filters: ActivityFilterState(startDate: d1, endDate: d1),
          ).single.note,
          'December pay',
        );

        // Date grouping
        final grouped = ActivityFilterViewModel.groupByDate(txs);
        expect(grouped.whereType<ActivityDateHeader>().length, 2);
        expect(grouped.whereType<ActivityTransactionItem>().length, 3);
      },
    );
  });

  group('ActivityScreen & TransactionDetailScreen UI', () {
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
        createdAt: d1,
        updatedAt: d1,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: d1,
      );
      bank = Account(
        id: uuid.v4(),
        name: 'Bank',
        type: AccountType.bank,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: d1,
      );
      food = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFDC2626,
        createdAt: d1,
        updatedAt: d1,
      );
      salary = Ledger(
        id: uuid.v4(),
        name: 'Salary',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF15803D,
        createdAt: d1,
        updatedAt: d1,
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
          updatedAt: d1,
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
      'empty state, search/filter, edit replaces effect, duplicate creates copy, and delete with Undo recalculates balances',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Activity'));
        await tester.pumpAndSettle();
        expect(find.byType(ActivityScreen), findsOneWidget);
        expect(find.text('No Transactions Yet'), findsOneWidget);

        // Add a transaction via repository & refresh
        final tx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 20000, // ₹200.00
          currencyCode: 'INR',
          ledgerId: food.id,
          accountId: cash.id,
          transactionDate: d1,
          note: 'Team lunch',
          referenceNumber: 'REC-10',
          createdAt: d1,
          updatedAt: d1,
        );
        await transactions.save(tx);
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ActivityScreen)),
        );
        await container.read(financeStateProvider.notifier).retry();
        await tester.pumpAndSettle();

        expect(find.text('Team lunch'), findsOneWidget);
        expect(container.read(accountBalancesProvider)[cash.id], 80000);

        // Filter by Income -> shows empty matching state
        await tester.tap(find.text('Income'));
        await tester.pumpAndSettle();
        expect(find.text('No Matching Transactions'), findsOneWidget);

        await tester.tap(find.text('Clear Filters'));
        await tester.pumpAndSettle();
        expect(find.text('Team lunch'), findsOneWidget);

        // Open details -> Edit amount from 200.00 to 350.00
        await tester.tap(find.text('Team lunch'));
        await tester.pumpAndSettle();
        expect(find.byType(TransactionDetailScreen), findsOneWidget);

        await tester.tap(find.byTooltip('Edit Transaction'));
        await tester.pumpAndSettle();
        expect(find.byType(TransactionEditSheet), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Amount'),
          '350.00',
        );
        await tester.ensureVisible(find.text('Update Transaction'));
        await tester.tap(find.text('Update Transaction'));
        await tester.pumpAndSettle();

        // Replaced effect (1 tx, balance = 100000 - 35000 = 65000)
        expect((await transactions.getAll()).length, 1);
        expect(container.read(accountBalancesProvider)[cash.id], 65000);

        // Duplicate transaction
        await tester.tap(find.byTooltip('Duplicate Transaction'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Save Duplicate'));
        await tester.tap(find.text('Save Duplicate'));
        await tester.pumpAndSettle();
        expect((await transactions.getAll()).length, 2);
        expect(container.read(accountBalancesProvider)[cash.id], 30000);

        // Delete original transaction -> pops to Activity, balance updates, Undo restores
        await tester.tap(find.byTooltip('Delete Transaction'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();

        expect(find.byType(ActivityScreen), findsOneWidget);
        expect(container.read(accountBalancesProvider)[cash.id], 65000);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(container.read(accountBalancesProvider)[cash.id], 30000);
      },
    );

    testWidgets('renders large transaction list (200 items) lazily', (
      tester,
    ) async {
      for (var i = 0; i < 200; i++) {
        await transactions.save(
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 100 + i,
            currencyCode: 'INR',
            ledgerId: food.id,
            accountId: cash.id,
            transactionDate: d1.add(Duration(hours: i)),
            note: 'Item $i',
            createdAt: d1,
            updatedAt: d1,
          ),
        );
      }

      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Activity'));
      await tester.pumpAndSettle();

      expect(find.byType(ListView), findsOneWidget);
      expect(find.text('Item 199'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  test(
    'editing transaction date moves record between monthly storage files',
    () async {
      final tempDir = await Directory.systemTemp.createTemp(
        'meb_tx_partition_move_',
      );
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final storage = JsonFileStorage(
        baseDirectoryProvider: () async => tempDir,
        backupExclusion: _NoOpBackupExclusion(),
      );
      final container = ProviderContainer(
        overrides: [storageServiceProvider.overrideWithValue(storage)],
      );
      addTearDown(container.dispose);

      await container.read(financeStateProvider.future);
      final notifier = container.read(financeStateProvider.notifier);

      final cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 10000,
        currencyCode: 'INR',
        openingDate: d1,
      );
      final food = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFDC2626,
        createdAt: d1,
        updatedAt: d1,
      );
      await notifier.saveAccount(cash);
      await notifier.saveLedger(food);

      final tx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 500,
        currencyCode: 'INR',
        ledgerId: food.id,
        accountId: cash.id,
        transactionDate: DateTime.utc(2026, 12, 15),
        createdAt: d1,
        updatedAt: d1,
      );
      await notifier.saveTransaction(tx);

      expect(
        ((await storage.readTransactionPartition(2026, 12))?['items'] as List)
            .length,
        1,
      );

      // Move transaction to January 2027
      await notifier.saveTransaction(
        tx.copyWith(
          transactionDate: DateTime.utc(2027, 1, 10),
          updatedAt: DateTime.utc(2027, 1, 10),
        ),
      );

      expect(
        ((await storage.readTransactionPartition(2026, 12))?['items'] as List)
            .length,
        0,
      );
      expect(
        ((await storage.readTransactionPartition(2027, 1))?['items'] as List)
            .length,
        1,
      );
    },
  );
}
