import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/data/local/backup_exclusion.dart';
import 'package:my_expense_book/data/local/json_file_storage.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _NoOpBackupExclusion implements BackupExclusionService {
  @override
  Future<void> excludeFromBackup(String path) async {}
}

class _FailingStorageService implements StorageService {
  bool shouldFailInit = true;
  late final JsonFileStorage _delegate;

  _FailingStorageService(Directory dir) {
    _delegate = JsonFileStorage(
      baseDirectoryProvider: () async => dir,
      backupExclusion: _NoOpBackupExclusion(),
    );
  }

  @override
  Future<void> initialize() async {
    if (shouldFailInit) {
      throw const StorageException(
        type: StorageErrorType.ioError,
        message: 'Simulated startup read failure',
      );
    }
    return _delegate.initialize();
  }

  @override
  Future<void> deleteFile(String relativePath) =>
      _delegate.deleteFile(relativePath);

  @override
  Future<bool> exists(String relativePath) => _delegate.exists(relativePath);

  @override
  Future<List<String>> listTransactionPartitions() =>
      _delegate.listTransactionPartitions();

  @override
  Future<Map<String, dynamic>?> readJson(String relativePath) =>
      _delegate.readJson(relativePath);

  @override
  Future<Map<String, dynamic>> readJsonRequired(String relativePath) =>
      _delegate.readJsonRequired(relativePath);

  @override
  Future<StorageManifest> readManifest() => _delegate.readManifest();

  @override
  Future<Map<String, dynamic>?> readTransactionPartition(int year, int month) =>
      _delegate.readTransactionPartition(year, month);

  @override
  Future<Map<String, dynamic>?> recoverFromSnapshot(String relativePath) =>
      _delegate.recoverFromSnapshot(relativePath);

  @override
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes) =>
      _delegate.writeBatch(writes);

  @override
  Future<void> writeJson(String relativePath, Map<String, dynamic> data) =>
      _delegate.writeJson(relativePath, data);

  @override
  Future<void> writeManifest(StorageManifest manifest) =>
      _delegate.writeManifest(manifest);

  @override
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  ) => _delegate.writeTransactionPartition(year, month, data);
}

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 9, 0);
  final t1 = DateTime.utc(2026, 12, 5, 14, 0);

  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meb_repo_state_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  ProviderContainer createContainer({StorageService? storage}) {
    final s =
        storage ??
        JsonFileStorage(
          baseDirectoryProvider: () async =>
              Directory(p.join(tempDir.path, 'book')),
          backupExclusion: _NoOpBackupExclusion(),
        );
    return ProviderContainer(
      overrides: [storageServiceProvider.overrideWithValue(s)],
    );
  }

  test(
    'full CRUD, derived balances, ledger rollups, edit/delete recalculation, and restart persistence',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(financeStateProvider.future);
      final notifier = container.read(financeStateProvider.notifier);

      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Personal',
        type: BookType.personal,
        currencyCode: 'USD',
        createdAt: t0,
        updatedAt: t0,
      );
      await notifier.saveBook(book);

      final checking = Account(
        id: uuid.v4(),
        name: 'Checking',
        type: AccountType.bank,
        openingBalanceMinor: 100000, // $1,000.00 (not income)
        currencyCode: 'USD',
        openingDate: t0,
      );
      final savings = Account(
        id: uuid.v4(),
        name: 'Savings',
        type: AccountType.bank,
        openingBalanceMinor: 50000, // $500.00
        currencyCode: 'USD',
        openingDate: t0,
      );
      await notifier.saveAccount(checking);
      await notifier.saveAccount(savings);

      final foodParent = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFDC2626,
        createdAt: t0,
        updatedAt: t0,
      );
      final coffeeChild = Ledger(
        id: uuid.v4(),
        name: 'Coffee',
        parentId: foodParent.id,
        type: LedgerType.expense,
        icon: 'coffee',
        color: 0xFFDC2626,
        createdAt: t0,
        updatedAt: t0,
      );
      final salaryLedger = Ledger(
        id: uuid.v4(),
        name: 'Salary',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF15803D,
        createdAt: t0,
        updatedAt: t0,
      );
      await notifier.saveLedger(foodParent);
      await notifier.saveLedger(coffeeChild);
      await notifier.saveLedger(salaryLedger);

      // Income: +$2,000.00 to Checking
      final incomeTx = Transaction(
        id: uuid.v4(),
        type: TransactionType.income,
        amountMinor: 200000,
        currencyCode: 'USD',
        ledgerId: salaryLedger.id,
        accountId: checking.id,
        transactionDate: t0,
        createdAt: t0,
        updatedAt: t0,
      );
      // Expense: -$15.00 on Coffee (child of Food) from Checking
      final coffeeTx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 1500,
        currencyCode: 'USD',
        ledgerId: coffeeChild.id,
        accountId: checking.id,
        transactionDate: t0,
        createdAt: t0,
        updatedAt: t0,
      );
      // Transfer: $300.00 Checking -> Savings (must NOT count as income/expense)
      final transferTx = Transaction(
        id: uuid.v4(),
        type: TransactionType.transfer,
        amountMinor: 30000,
        currencyCode: 'USD',
        accountId: checking.id,
        destinationAccountId: savings.id,
        transactionDate: t1,
        createdAt: t1,
        updatedAt: t1,
      );

      await notifier.saveTransaction(incomeTx);
      await notifier.saveTransaction(coffeeTx);
      await notifier.saveTransaction(transferTx);

      var balances = container.read(accountBalancesProvider);
      // Checking: 100000 + 200000 - 1500 - 30000 = 268500
      expect(balances[checking.id], 268500);
      // Savings: 50000 + 30000 = 80000
      expect(balances[savings.id], 80000);
      expect(container.read(totalIncomeProvider), 200000);
      expect(container.read(totalExpenseProvider), 1500);
      expect(container.read(netWorthProvider), 348500);
      // Parent Food ledger rolls up child Coffee spending (counted once!)
      expect(container.read(ledgerSpendingProvider(foodParent.id)), 1500);
      expect(container.read(ledgerSpendingProvider(coffeeChild.id)), 1500);

      // Edit coffeeTx amount ($15.00 -> $25.00) and move to next month (2027-01)
      final editedCoffee = coffeeTx.copyWith(
        amountMinor: 2500,
        transactionDate: DateTime.utc(2027, 1, 3),
        updatedAt: DateTime.utc(2027, 1, 3),
      );
      await notifier.saveTransaction(editedCoffee);

      balances = container.read(accountBalancesProvider);
      expect(balances[checking.id], 267500);
      expect(container.read(totalExpenseProvider), 2500);
      expect(container.read(ledgerSpendingProvider(foodParent.id)), 2500);

      // Delete coffeeTx -> all derived values update immediately
      await notifier.deleteTransaction(coffeeTx.id);
      balances = container.read(accountBalancesProvider);
      expect(balances[checking.id], 270000);
      expect(container.read(totalExpenseProvider), 0);
      expect(container.read(ledgerSpendingProvider(foodParent.id)), 0);

      // Restart persistence check with a brand-new ProviderContainer
      final restarted = createContainer();
      addTearDown(restarted.dispose);
      final reloadedState = await restarted.read(financeStateProvider.future);
      expect(reloadedState.books.length, 1);
      expect(reloadedState.accounts.length, 2);
      expect(reloadedState.ledgers.length, 3);
      expect(reloadedState.transactions.length, 2);
      expect(restarted.read(accountBalancesProvider)[checking.id], 270000);
    },
  );

  test(
    'hierarchy traversal, cycle detection, and referential integrity',
    () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(financeStateProvider.future);
      final notifier = container.read(financeStateProvider.notifier);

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
      final grandChild = Ledger(
        id: uuid.v4(),
        name: 'GrandChild',
        parentId: child.id,
        type: LedgerType.expense,
        icon: 'folder',
        color: 0xFF6D28D9,
        createdAt: t0,
        updatedAt: t0,
      );

      await notifier.saveLedger(root);
      await notifier.saveLedger(child);
      await notifier.saveLedger(grandChild);

      final tree = LedgerTreeIndex(
        container.read(financeStateProvider).requireValue.ledgers,
      );
      expect(tree.ancestorsOf(grandChild.id).map((l) => l.id), [
        child.id,
        root.id,
      ]);
      expect(tree.descendantsOf(root.id).map((l) => l.id), [
        child.id,
        grandChild.id,
      ]);
      expect(tree.depthOf(grandChild.id), 2);

      // Cycle detection on save
      await expectLater(
        notifier.saveLedger(root.copyWith(parentId: grandChild.id)),
        throwsA(isA<DomainValidationException>()),
      );

      // Referential integrity: cannot delete parent ledger with children
      await expectLater(
        notifier.deleteLedger(root.id),
        throwsA(isA<DomainValidationException>()),
      );

      // Referential integrity: cannot save transaction with unknown account
      await expectLater(
        notifier.saveTransaction(
          Transaction(
            id: uuid.v4(),
            type: TransactionType.expense,
            amountMinor: 500,
            currencyCode: 'USD',
            ledgerId: grandChild.id,
            accountId: uuid.v4(),
            transactionDate: t0,
            createdAt: t0,
            updatedAt: t0,
          ),
        ),
        throwsA(isA<DomainValidationException>()),
      );
    },
  );

  test('error propagation, retry handling, and concurrent mutations', () async {
    final failingStorage = _FailingStorageService(
      Directory(p.join(tempDir.path, 'retry_book')),
    );
    final container = createContainer(storage: failingStorage);
    addTearDown(container.dispose);

    await expectLater(
      container.read(financeStateProvider.future),
      throwsA(isA<StorageException>()),
    );

    failingStorage.shouldFailInit = false;
    await container.read(financeStateProvider.notifier).retry();
    final loaded = container.read(financeStateProvider);
    expect(loaded.hasValue, isTrue);

    // Concurrent account saves via notifier
    final notifier = container.read(financeStateProvider.notifier);
    await Future.wait(
      List.generate(
        5,
        (i) => notifier.saveAccount(
          Account(
            id: uuid.v4(),
            name: 'Account $i',
            type: AccountType.cash,
            openingBalanceMinor: i * 1000,
            currencyCode: 'USD',
            openingDate: t0,
          ),
        ),
      ),
    );
    expect(
      container.read(financeStateProvider).requireValue.accounts.length,
      5,
    );
  });

  test('fake repositories integrate cleanly with ProviderContainer', () async {
    final container = ProviderContainer(
      overrides: [
        financeBookRepositoryProvider.overrideWithValue(
          InMemoryFinanceBookRepository(),
        ),
        ledgerRepositoryProvider.overrideWithValue(InMemoryLedgerRepository()),
        accountRepositoryProvider.overrideWithValue(
          InMemoryAccountRepository(),
        ),
        transactionRepositoryProvider.overrideWithValue(
          InMemoryTransactionRepository(),
        ),
        budgetRepositoryProvider.overrideWithValue(InMemoryBudgetRepository()),
        contactRepositoryProvider.overrideWithValue(
          InMemoryContactRepository(),
        ),
        recurringRuleRepositoryProvider.overrideWithValue(
          InMemoryRecurringRuleRepository(),
        ),
        accountingEntryRepositoryProvider.overrideWithValue(
          InMemoryAccountingEntryRepository(),
        ),
        appSettingsRepositoryProvider.overrideWithValue(
          InMemoryAppSettingsRepository(),
        ),
        storageServiceProvider.overrideWithValue(
          _FailingStorageService(Directory(p.join(tempDir.path, 'unused')))
            ..shouldFailInit = false,
        ),
      ],
    );
    addTearDown(container.dispose);

    await container.read(financeStateProvider.future);
    final acc = Account(
      id: uuid.v4(),
      name: 'Cash',
      type: AccountType.cash,
      openingBalanceMinor: 5000,
      currencyCode: 'USD',
      openingDate: t0,
    );
    await container.read(financeStateProvider.notifier).saveAccount(acc);
    expect(container.read(accountBalancesProvider)[acc.id], 5000);
  });
}
