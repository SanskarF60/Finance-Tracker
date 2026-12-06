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
import 'package:my_expense_book/features/ledgers/presentation/ledger_form_screen.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_tree_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledgers_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _NoOpBackupExclusion implements BackupExclusionService {
  @override
  Future<void> excludeFromBackup(String path) async {}
}

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 9, 0);

  group('LedgerTreeViewModel (Deep Nesting & Recents)', () {
    test('supports 6+ arbitrary nesting levels without depth limit', () {
      final ledgers = <Ledger>[];
      String? parentId;
      for (var i = 1; i <= 6; i++) {
        final l = Ledger(
          id: uuid.v4(),
          name: 'Level $i',
          parentId: parentId,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        ledgers.add(l);
        parentId = l.id;
      }

      final tree = LedgerTreeIndex(ledgers);
      final expandedAll = {for (final l in ledgers) l.id};
      final visible = LedgerTreeViewModel.buildVisibleTree(
        tree: tree,
        expandedIds: expandedAll,
        typeFilter: LedgerType.expense,
        showArchived: false,
      );

      expect(visible.length, 6);
      expect(visible.last.depth, 5);
      expect(
        visible.last.breadcrumb,
        'Level 1 > Level 2 > Level 3 > Level 4 > Level 5 > Level 6',
      );
    });

    test('extracts recently used active ledgers in recency order', () {
      final l1 = Ledger(
        id: uuid.v4(),
        name: 'Coffee',
        type: LedgerType.expense,
        icon: 'coffee',
        color: 0xFF6D28D9,
        createdAt: t0,
        updatedAt: t0,
      );
      final l2 = Ledger(
        id: uuid.v4(),
        name: 'Groceries',
        type: LedgerType.expense,
        icon: 'shopping_cart',
        color: 0xFFEA580C,
        createdAt: t0,
        updatedAt: t0,
      );
      final archived = Ledger(
        id: uuid.v4(),
        name: 'Old',
        type: LedgerType.expense,
        icon: 'folder',
        color: 0xFF64748B,
        isArchived: true,
        createdAt: t0,
        updatedAt: t0,
      );

      final tree = LedgerTreeIndex([l1, l2, archived]);
      final accId = uuid.v4();
      final txs = [
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 100,
          currencyCode: 'INR',
          ledgerId: archived.id,
          accountId: accId,
          transactionDate: t0.add(const Duration(hours: 3)),
          createdAt: t0,
          updatedAt: t0,
        ),
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 200,
          currencyCode: 'INR',
          ledgerId: l2.id,
          accountId: accId,
          transactionDate: t0.add(const Duration(hours: 2)),
          createdAt: t0,
          updatedAt: t0,
        ),
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 300,
          currencyCode: 'INR',
          ledgerId: l1.id,
          accountId: accId,
          transactionDate: t0.add(const Duration(hours: 1)),
          createdAt: t0,
          updatedAt: t0,
        ),
      ];

      final recents = LedgerTreeViewModel.recentLedgers(
        transactionsDesc: txs,
        tree: tree,
        typeFilter: LedgerType.expense,
      );
      expect(recents.map((l) => l.name), ['Groceries', 'Coffee']);
    });
  });

  group('LedgersScreen, LedgerFormScreen & LedgerSelectorSheet UI', () {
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
      'create main & sub-ledgers, duplicate names, expand/collapse, flat view, archive/restore, and delete guard',
      (tester) async {
        final acc = Account(
          id: uuid.v4(),
          name: 'Cash',
          type: AccountType.cash,
          openingBalanceMinor: 50000,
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
        final restricted = Ledger(
          id: uuid.v4(),
          name: 'Leaf Only',
          type: LedgerType.expense,
          icon: 'category',
          color: 0xFF64748B,
          allowChildren: false,
          createdAt: t0,
          updatedAt: t0,
        );
        await accounts.save(acc);
        await ledgers.save(food);
        await ledgers.save(restricted);
        await transactions.save(
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 1500,
            currencyCode: 'INR',
            ledgerId: food.id,
            accountId: acc.id,
            transactionDate: t0,
            createdAt: t0,
            updatedAt: t0,
          ),
        );

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ledgers'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgersScreen), findsOneWidget);

        // Restricted ledger must NOT show Add Sub-Ledger button
        expect(find.byTooltip('Add Sub-Ledger to Leaf Only'), findsNothing);
        expect(find.byTooltip('Add Sub-Ledger to Food'), findsOneWidget);

        // Create sub-ledger under Food
        await tester.tap(find.byTooltip('Add Sub-Ledger to Food'));
        await tester.pumpAndSettle();
        expect(find.byType(LedgerFormScreen), findsOneWidget);
        expect(find.text('New Sub-Ledger'), findsOneWidget);

        await tester.enterText(
          find.widgetWithText(TextField, 'Ledger Name'),
          'Coffee',
        );
        await tester.tap(find.text('Create Ledger'));
        await tester.pumpAndSettle();

        // Expand All shows Coffee under Food
        await tester.tap(find.text('Expand All'));
        await tester.pumpAndSettle();
        expect(find.text('Coffee'), findsOneWidget);

        // Create duplicate-named sub-ledger under Food (allowed by UUID)
        await tester.tap(find.byTooltip('Add Sub-Ledger to Food'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Ledger Name'),
          'Coffee',
        );
        await tester.tap(find.text('Create Ledger'));
        await tester.pumpAndSettle();
        expect(find.text('Coffee'), findsNWidgets(2));

        // Switch to Flat View -> shows breadcrumb "Food > Coffee"
        await tester.tap(find.byTooltip('Switch to Flat View'));
        await tester.pumpAndSettle();
        expect(find.text('Food > Coffee'), findsNWidgets(2));

        // Switch back to Tree View & Collapse All
        await tester.tap(find.byTooltip('Switch to Tree View'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Collapse All'));
        await tester.pumpAndSettle();
        expect(find.text('Coffee'), findsNothing);

        // Edit Food -> attempt delete blocked due to children/transactions
        await tester.tap(find.byTooltip('Edit Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Delete Ledger'));
        await tester.pumpAndSettle();
        expect(find.text('Cannot Delete Ledger'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Archive Food -> hidden until Archived filter is enabled
        await tester.tap(find.byTooltip('Archive Ledger'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Archive'));
        await tester.pumpAndSettle();
        expect(find.text('Food'), findsNothing);

        await tester.tap(find.text('Archived'));
        await tester.pumpAndSettle();
        expect(find.text('Food'), findsOneWidget);

        // Restore Food
        await tester.tap(find.byTooltip('Edit Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Restore Ledger'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Archived'));
        await tester.pumpAndSettle();
        expect(find.text('Food'), findsOneWidget);
      },
    );

    testWidgets(
      'moving ledger excludes self and descendants in parent picker and LedgerSelectorSheet supports search',
      (tester) async {
        final parent = Ledger(
          id: uuid.v4(),
          name: 'Travel',
          type: LedgerType.expense,
          icon: 'flight',
          color: 0xFF2563EB,
          createdAt: t0,
          updatedAt: t0,
        );
        final child = Ledger(
          id: uuid.v4(),
          name: 'Flights',
          parentId: parent.id,
          type: LedgerType.expense,
          icon: 'flight',
          color: 0xFF2563EB,
          createdAt: t0,
          updatedAt: t0,
        );
        final other = Ledger(
          id: uuid.v4(),
          name: 'Business',
          type: LedgerType.expense,
          icon: 'work',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        await ledgers.save(parent);
        await ledgers.save(child);
        await ledgers.save(other);

        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Ledgers'));
        await tester.pumpAndSettle();

        // Edit Travel -> open Parent Ledger picker
        await tester.tap(find.byTooltip('Edit Travel'));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.account_tree_outlined));
        await tester.pumpAndSettle();

        expect(find.byType(LedgerSelectorSheet), findsOneWidget);
        // Self (Travel) and descendant (Flights) must be excluded!
        expect(find.text('Flights'), findsNothing);
        expect(find.text('Business'), findsOneWidget);

        // Move Travel under Business
        await tester.tap(find.text('Business'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Update Ledger'));
        await tester.pumpAndSettle();

        final updatedTravel = await ledgers.getById(parent.id);
        expect(updatedTravel?.parentId, other.id);
      },
    );
  });

  test('nested ledgers persist across JsonFileStorage restart', () async {
    final tempDir = await Directory.systemTemp.createTemp(
      'meb_ledger_restart_',
    );
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    ProviderContainer newContainer() => ProviderContainer(
      overrides: [
        storageServiceProvider.overrideWithValue(
          JsonFileStorage(
            baseDirectoryProvider: () async => tempDir,
            backupExclusion: _NoOpBackupExclusion(),
          ),
        ),
      ],
    );

    final c1 = newContainer();
    await c1.read(financeStateProvider.future);
    final n1 = c1.read(financeStateProvider.notifier);

    final root = Ledger(
      id: uuid.v4(),
      name: 'Root',
      type: LedgerType.expense,
      icon: 'folder',
      color: 0xFF6D28D9,
      createdAt: t0,
      updatedAt: t0,
    );
    final child = Ledger(
      id: uuid.v4(),
      name: 'Child',
      parentId: root.id,
      type: LedgerType.expense,
      icon: 'folder',
      color: 0xFF6D28D9,
      createdAt: t0,
      updatedAt: t0,
    );
    await n1.saveLedger(root);
    await n1.saveLedger(child);
    c1.dispose();

    final c2 = newContainer();
    addTearDown(c2.dispose);
    final state2 = await c2.read(financeStateProvider.future);
    expect(state2.ledgers.length, 2);
    expect(state2.ledgerTree.ancestorsOf(child.id).single.id, root.id);
  });
}
