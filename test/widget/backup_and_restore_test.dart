import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/backup/presentation/backup_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FailingRestoreStorage extends InMemoryStorageService {
  bool failNextBatch = false;
  final Set<String> _partitions = {};

  @override
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  ) async {
    _partitions.add('$year-${month.toString().padLeft(2, '0')}');
    await super.writeTransactionPartition(year, month, data);
  }

  @override
  Future<List<String>> listTransactionPartitions() async {
    final sorted = _partitions.toList()..sort();
    return sorted;
  }

  @override
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes) async {
    if (failNextBatch) {
      failNextBatch = false;
      throw StateError('Simulated interrupted storage write');
    }
    for (final key in writes.keys) {
      if (key.startsWith('transactions/') && key.endsWith('.json')) {
        _partitions.add(
          key.substring('transactions/'.length, key.length - '.json'.length),
        );
      }
    }
    await super.writeBatch(writes);
  }
}

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 1, 10);

  group('Part 23 — BackupService Security, Validation, Migration & Rollback', () {
    late _FailingRestoreStorage storage;
    late BackupService service;
    late Account cash;
    late Ledger food;
    late Transaction tx;

    setUp(() async {
      storage = _FailingRestoreStorage();
      await storage.initialize();
      service = BackupService(storage);

      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Primary Book',
        type: BookType.personal,
        currencyCode: 'INR',
        createdAt: now,
        updatedAt: now,
      );
      await JsonFinanceBookRepository(storage).save(book);

      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: now,
      );
      await JsonAccountRepository(storage).save(cash);

      food = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      await JsonLedgerRepository(storage).save(food);

      tx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 4500,
        currencyCode: 'INR',
        accountId: cash.id,
        ledgerId: food.id,
        transactionDate: now,
        note: 'Lunch',
        createdAt: now,
        updatedAt: now,
      );
      await JsonTransactionRepository(storage).save(tx);

      await JsonAppSettingsRepository(storage).save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );
    });

    test(
      'round-trips unencrypted backup, creates pre-restore snapshot, and restores deleted data',
      () async {
        final exported = await service.buildBackupJson(label: 'Full export');
        expect(exported.metadata.transactionCount, 1);
        expect(exported.metadata.encrypted, isFalse);

        // Delete transaction in live storage
        await JsonTransactionRepository(storage).delete(tx.id);
        expect(await JsonTransactionRepository(storage).getAll(), isEmpty);

        // Inspect & restore
        final preview = service.inspectBackup(exported.jsonText);
        final snapshot = await service.restoreFromPreview(preview);
        expect(snapshot.isRecoverySnapshot, isTrue);

        final restoredTxs = await JsonTransactionRepository(storage).getAll();
        expect(restoredTxs.length, 1);
        expect(restoredTxs.first.id, tx.id);
        expect(restoredTxs.first.amountMinor, 4500);
      },
    );

    test(
      'encrypts with PBKDF2 + AES-256-GCM and rejects wrong password or tampered ciphertext',
      () async {
        final exported = await service.buildBackupJson(
          password: 'StrongPassword!123',
        );
        expect(exported.metadata.encrypted, isTrue);
        expect(exported.jsonText.contains('Lunch'), isFalse);

        // Wrong password rejected
        expect(
          () => service.inspectBackup(
            exported.jsonText,
            password: 'WrongPassword',
          ),
          throwsA(isA<BackupException>()),
        );

        // Missing password rejected
        expect(
          () => service.inspectBackup(exported.jsonText),
          throwsA(isA<BackupException>()),
        );

        // Correct password succeeds
        final preview = service.inspectBackup(
          exported.jsonText,
          password: 'StrongPassword!123',
        );
        expect(preview.data.transactions.single.note, 'Lunch');
      },
    );

    test(
      'rejects malformed, incompatible, tampered, and oversized backups, and migrates v1',
      () async {
        // Malformed
        expect(
          () => service.inspectBackup('not json at all'),
          throwsA(isA<BackupException>()),
        );

        // Oversized (> 50 MB)
        final huge = ' ' * (BackupService.maxBackupBytes + 10);
        expect(
          () => service.inspectBackup(huge),
          throwsA(isA<BackupException>()),
        );

        // Incompatible future schemaVersion
        final exported = await service.buildBackupJson();
        final futureMap = jsonDecode(exported.jsonText) as Map<String, dynamic>;
        futureMap['schemaVersion'] = 99;
        expect(
          () => service.inspectBackup(jsonEncode(futureMap)),
          throwsA(isA<BackupException>()),
        );

        // Tampered payload fails SHA-256 integrity check
        final tamperedMap =
            jsonDecode(exported.jsonText) as Map<String, dynamic>;
        final tamperedData = tamperedMap['data'] as Map<String, dynamic>;
        (tamperedData['accounts'] as List).clear();
        expect(
          () => service.inspectBackup(jsonEncode(tamperedMap)),
          throwsA(isA<BackupException>()),
        );

        // v1 -> v2 migration (missing recurringRules / accountingEntries in v1)
        final v1Map = jsonDecode(exported.jsonText) as Map<String, dynamic>;
        v1Map['schemaVersion'] = 1;
        final v1Data = Map<String, dynamic>.from(v1Map['data'] as Map)
          ..remove('recurringRules')
          ..remove('accountingEntries');
        v1Map['data'] = v1Data;
        v1Map['integritySha256'] = sha256
            .convert(utf8.encode(jsonEncode(v1Data)))
            .toString();

        final migratedPreview = service.inspectBackup(jsonEncode(v1Map));
        expect(migratedPreview.metadata.schemaVersion, 1);
        expect(migratedPreview.data.transactions.length, 1);
        expect(migratedPreview.data.recurringRules, isEmpty);
      },
    );

    test(
      'rolls back to recovery snapshot when restore storage operation is interrupted',
      () async {
        final exported = await service.buildBackupJson();
        final preview = service.inspectBackup(exported.jsonText);

        // Simulate interrupted writeBatch during restore
        storage.failNextBatch = true;

        await expectLater(
          () => service.restoreFromPreview(preview),
          throwsA(isA<BackupException>()),
        );

        // Live data must still be intact via rollback
        final txsAfterRollback = await JsonTransactionRepository(
          storage,
        ).getAll();
        expect(txsAfterRollback.length, 1);
        expect(txsAfterRollback.first.id, tx.id);
      },
    );
  });

  group('Part 23 — BackupScreen UI', () {
    testWidgets(
      'displays sandbox notice, creates manual backup, and opens restore confirmation',
      (tester) async {
        final storage = InMemoryStorageService();
        await storage.initialize();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              storageServiceProvider.overrideWithValue(storage),
              financeBookRepositoryProvider.overrideWithValue(
                JsonFinanceBookRepository(storage),
              ),
              ledgerRepositoryProvider.overrideWithValue(
                JsonLedgerRepository(storage),
              ),
              accountRepositoryProvider.overrideWithValue(
                JsonAccountRepository(storage),
              ),
              transactionRepositoryProvider.overrideWithValue(
                JsonTransactionRepository(storage),
              ),
              budgetRepositoryProvider.overrideWithValue(
                JsonBudgetRepository(storage),
              ),
              contactRepositoryProvider.overrideWithValue(
                JsonContactRepository(storage),
              ),
              recurringRuleRepositoryProvider.overrideWithValue(
                JsonRecurringRuleRepository(storage),
              ),
              accountingEntryRepositoryProvider.overrideWithValue(
                JsonAccountingEntryRepository(storage),
              ),
              appSettingsRepositoryProvider.overrideWithValue(
                JsonAppSettingsRepository(storage),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.light,
              home: const BackupScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Exported files leave the app sandbox'),
          findsOneWidget,
        );
        expect(find.text('No local backups yet'), findsOneWidget);

        await tester.tap(find.text('Create Backup'));
        await tester.pumpAndSettle();

        expect(find.text('Manual backup'), findsOneWidget);
        expect(find.text('Restore'), findsOneWidget);

        await tester.tap(find.text('Restore'));
        await tester.pumpAndSettle();
        expect(find.text('Restore Backup?'), findsOneWidget);
      },
    );
  });
}
