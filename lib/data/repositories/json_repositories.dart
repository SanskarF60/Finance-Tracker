import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/repositories/repositories.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/domain_rules.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';

/// Shared helper for reading/writing JSON collection files (`{"items": [...]}`).
Future<List<T>> _readCollection<T>(
  StorageService storage,
  String path,
  T Function(Map<String, dynamic>) fromJson,
) async {
  final raw = await storage.readJson(path);
  if (raw == null) return <T>[];
  final items = raw['items'];
  if (items is! List) {
    throw DomainValidationException(
      field: path,
      message: 'Expected "items" list in $path.',
    );
  }
  return items
      .map((item) => fromJson(item as Map<String, dynamic>))
      .toList(growable: false);
}

Future<void> _writeCollection<T>(
  StorageService storage,
  String path,
  List<T> items,
  Map<String, dynamic> Function(T) toJson,
) {
  return storage.writeJson(path, {
    'items': items.map(toJson).toList(growable: false),
  });
}

class JsonFinanceBookRepository implements FinanceBookRepository {
  const JsonFinanceBookRepository(this._storage);

  static const String fileName = 'books.json';
  final StorageService _storage;

  @override
  Future<List<FinanceBook>> getAll() =>
      _readCollection(_storage, fileName, FinanceBook.fromJson);

  @override
  Future<FinanceBook?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(FinanceBook book) async {
    final all = (await getAll()).toList();
    final idx = all.indexWhere((b) => b.id == book.id);
    if (idx >= 0) {
      all[idx] = book;
    } else {
      all.add(book);
    }
    await _writeCollection(_storage, fileName, all, (b) => b.toJson());

    final manifest = await _storage.readManifest();
    if (manifest.activeBookId == null) {
      await _storage.writeManifest(
        manifest.copyWith(
          activeBookId: book.id,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
    }
  }

  @override
  Future<void> delete(String id) async {
    final all = (await getAll()).where((b) => b.id != id).toList();
    await _writeCollection(_storage, fileName, all, (b) => b.toJson());
  }
}

class JsonLedgerRepository implements LedgerRepository {
  const JsonLedgerRepository(this._storage);

  static const String fileName = 'ledgers.json';
  final StorageService _storage;

  @override
  Future<List<Ledger>> getAll() =>
      _readCollection(_storage, fileName, Ledger.fromJson);

  @override
  Future<Ledger?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(Ledger ledger) async {
    final all = (await getAll()).toList();
    final idx = all.indexWhere((l) => l.id == ledger.id);
    if (idx >= 0) {
      all[idx] = ledger;
    } else {
      all.add(ledger);
    }
    LedgerHierarchyRules.validateAll(all);
    await _writeCollection(_storage, fileName, all, (l) => l.toJson());
  }

  @override
  Future<void> saveAll(List<Ledger> ledgers) async {
    LedgerHierarchyRules.validateAll(ledgers);
    await _writeCollection(_storage, fileName, ledgers, (l) => l.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final all = await getAll();
    if (all.any((l) => l.parentId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete ledger with existing child sub-ledgers.',
      );
    }

    final transactions = await JsonTransactionRepository(_storage).getAll();
    if (transactions.any((t) => t.ledgerId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete ledger referenced by existing transactions.',
      );
    }

    final budgets = await JsonBudgetRepository(_storage).getAll();
    if (budgets.any((b) => b.ledgerId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete ledger referenced by existing budgets.',
      );
    }

    final rules = await JsonRecurringRuleRepository(_storage).getAll();
    if (rules.any((r) => r.ledgerId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete ledger referenced by recurring rules.',
      );
    }

    final remaining = all.where((l) => l.id != id).toList();
    await _writeCollection(_storage, fileName, remaining, (l) => l.toJson());
  }
}

class JsonAccountRepository implements AccountRepository {
  const JsonAccountRepository(this._storage);

  static const String fileName = 'accounts.json';
  final StorageService _storage;

  @override
  Future<List<Account>> getAll() =>
      _readCollection(_storage, fileName, Account.fromJson);

  @override
  Future<Account?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(Account account) async {
    final all = (await getAll()).toList();
    final idx = all.indexWhere((a) => a.id == account.id);
    if (idx >= 0) {
      all[idx] = account;
    } else {
      all.add(account);
    }
    await _writeCollection(_storage, fileName, all, (a) => a.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final transactions = await JsonTransactionRepository(_storage).getAll();
    if (transactions.any(
      (t) => t.accountId == id || t.destinationAccountId == id,
    )) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete account referenced by existing transactions.',
      );
    }

    final rules = await JsonRecurringRuleRepository(_storage).getAll();
    if (rules.any((r) => r.accountId == id || r.destinationAccountId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete account referenced by recurring rules.',
      );
    }

    final entries = await JsonAccountingEntryRepository(_storage).getAll();
    if (entries.any((e) => e.accountId == id)) {
      throw const DomainValidationException(
        field: 'id',
        message: 'Cannot delete account referenced by accounting entries.',
      );
    }

    final all = (await getAll()).where((a) => a.id != id).toList();
    await _writeCollection(_storage, fileName, all, (a) => a.toJson());
  }
}

class JsonTransactionRepository implements TransactionRepository {
  const JsonTransactionRepository(this._storage);

  final StorageService _storage;

  static String _partitionRelPath(int year, int month) =>
      'transactions/${StorageManifest.partitionKey(year, month)}.json';

  Future<List<Transaction>> _readPartition(int year, int month) async {
    final raw = await _storage.readTransactionPartition(year, month);
    if (raw == null) return <Transaction>[];
    final items = raw['items'];
    if (items is! List) {
      throw const DomainValidationException(
        field: 'items',
        message: 'Transaction partition "items" must be a list.',
      );
    }
    return items
        .map((e) => Transaction.fromJson(e as Map<String, dynamic>))
        .toList(growable: false);
  }

  @override
  Future<List<Transaction>> getAll() async {
    final keys = await _storage.listTransactionPartitions();
    final all = <Transaction>[];
    for (final key in keys) {
      final parts = key.split('-');
      if (parts.length != 2) continue;
      final year = int.tryParse(parts[0]);
      final month = int.tryParse(parts[1]);
      if (year == null || month == null) continue;
      all.addAll(await _readPartition(year, month));
    }
    return List.unmodifiable(all);
  }

  @override
  Future<Transaction?> getById(String id) async {
    final all = await getAll();
    for (final tx in all) {
      if (tx.id == id) return tx;
    }
    return null;
  }

  @override
  Future<void> save(Transaction transaction) async {
    await _validateReferences(transaction);

    final existing = await getById(transaction.id);
    final newYear = transaction.transactionDate.year;
    final newMonth = transaction.transactionDate.month;
    final newKey = StorageManifest.partitionKey(newYear, newMonth);

    if (existing != null) {
      final oldYear = existing.transactionDate.year;
      final oldMonth = existing.transactionDate.month;
      final oldKey = StorageManifest.partitionKey(oldYear, oldMonth);

      if (oldKey != newKey) {
        final oldItems = (await _readPartition(
          oldYear,
          oldMonth,
        )).where((t) => t.id != transaction.id).toList();
        final newItems = (await _readPartition(newYear, newMonth)).toList()
          ..add(transaction);

        final manifest = await _storage.readManifest();
        final partitions = Set<String>.from(manifest.transactionPartitions)
          ..add(newKey);
        final sortedPartitions = partitions.toList()..sort();
        final updatedManifest = manifest.copyWith(
          transactionPartitions: sortedPartitions,
          updatedAt: DateTime.now().toUtc(),
        );

        await _storage.writeBatch({
          _partitionRelPath(oldYear, oldMonth): {
            'partition': oldKey,
            'items': oldItems.map((t) => t.toJson()).toList(),
          },
          _partitionRelPath(newYear, newMonth): {
            'partition': newKey,
            'items': newItems.map((t) => t.toJson()).toList(),
          },
          StorageManifest.manifestFileName: updatedManifest.toJson(),
        });
        return;
      }
    }

    final items = (await _readPartition(newYear, newMonth)).toList();
    final idx = items.indexWhere((t) => t.id == transaction.id);
    if (idx >= 0) {
      items[idx] = transaction;
    } else {
      items.add(transaction);
    }

    await _storage.writeTransactionPartition(newYear, newMonth, {
      'partition': newKey,
      'items': items.map((t) => t.toJson()).toList(),
    });
  }

  @override
  Future<void> delete(String id) async {
    final existing = await getById(id);
    if (existing == null) return;

    final year = existing.transactionDate.year;
    final month = existing.transactionDate.month;
    final key = StorageManifest.partitionKey(year, month);
    final remaining = (await _readPartition(
      year,
      month,
    )).where((t) => t.id != id).toList();

    final entriesRepo = JsonAccountingEntryRepository(_storage);
    final entries = await entriesRepo.getAll();
    final hasLinkedEntries = entries.any((e) => e.transactionId == id);

    if (hasLinkedEntries) {
      final remainingEntries = entries
          .where((e) => e.transactionId != id)
          .toList();
      await _storage.writeBatch({
        _partitionRelPath(year, month): {
          'partition': key,
          'items': remaining.map((t) => t.toJson()).toList(),
        },
        JsonAccountingEntryRepository.fileName: {
          'items': remainingEntries.map((e) => e.toJson()).toList(),
        },
      });
      return;
    }

    await _storage.writeTransactionPartition(year, month, {
      'partition': key,
      'items': remaining.map((t) => t.toJson()).toList(),
    });
  }

  Future<void> _validateReferences(Transaction transaction) async {
    final accounts = await JsonAccountRepository(_storage).getAll();
    final sourceAccount = accounts.cast<Account?>().firstWhere(
      (a) => a?.id == transaction.accountId,
      orElse: () => null,
    );
    if (sourceAccount == null) {
      throw const DomainValidationException(
        field: 'accountId',
        message: 'Referenced source account does not exist.',
      );
    }

    Account? destinationAccount;
    if (transaction.type == TransactionType.transfer) {
      destinationAccount = accounts.cast<Account?>().firstWhere(
        (a) => a?.id == transaction.destinationAccountId,
        orElse: () => null,
      );
      if (destinationAccount == null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message: 'Referenced destination account does not exist.',
        );
      }
    }

    Ledger? ledger;
    if (transaction.ledgerId != null) {
      final ledgers = await JsonLedgerRepository(_storage).getAll();
      ledger = ledgers.cast<Ledger?>().firstWhere(
        (l) => l?.id == transaction.ledgerId,
        orElse: () => null,
      );
      if (ledger == null) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'Referenced ledger does not exist.',
        );
      }
    }

    if (transaction.contactId != null) {
      final contact = await JsonContactRepository(
        _storage,
      ).getById(transaction.contactId!);
      if (contact == null) {
        throw const DomainValidationException(
          field: 'contactId',
          message: 'Referenced contact does not exist.',
        );
      }
    }

    final books = await JsonFinanceBookRepository(_storage).getAll();
    if (books.isNotEmpty) {
      final manifest = await _storage.readManifest();
      final activeBook = books.firstWhere(
        (b) => b.id == manifest.activeBookId,
        orElse: () => books.first,
      );
      TransactionRules.validateRelationships(
        transaction: transaction,
        book: activeBook,
        sourceAccount: sourceAccount,
        destinationAccount: destinationAccount,
        ledger: ledger,
      );
    }
  }
}

class JsonBudgetRepository implements BudgetRepository {
  const JsonBudgetRepository(this._storage);

  static const String fileName = 'budgets.json';
  final StorageService _storage;

  @override
  Future<List<Budget>> getAll() =>
      _readCollection(_storage, fileName, Budget.fromJson);

  @override
  Future<Budget?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(Budget budget) async {
    final ledger = await JsonLedgerRepository(
      _storage,
    ).getById(budget.ledgerId);
    if (ledger == null) {
      throw const DomainValidationException(
        field: 'ledgerId',
        message: 'Budget references a non-existent ledger.',
      );
    }
    final all = (await getAll()).toList();
    final idx = all.indexWhere((b) => b.id == budget.id);
    if (idx >= 0) {
      all[idx] = budget;
    } else {
      all.add(budget);
    }
    await _writeCollection(_storage, fileName, all, (b) => b.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final all = (await getAll()).where((b) => b.id != id).toList();
    await _writeCollection(_storage, fileName, all, (b) => b.toJson());
  }
}

class JsonContactRepository implements ContactRepository {
  const JsonContactRepository(this._storage);

  static const String fileName = 'contacts.json';
  final StorageService _storage;

  @override
  Future<List<Contact>> getAll() =>
      _readCollection(_storage, fileName, Contact.fromJson);

  @override
  Future<Contact?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(Contact contact) async {
    final all = (await getAll()).toList();
    final idx = all.indexWhere((c) => c.id == contact.id);
    if (idx >= 0) {
      all[idx] = contact;
    } else {
      all.add(contact);
    }
    await _writeCollection(_storage, fileName, all, (c) => c.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final all = (await getAll()).where((c) => c.id != id).toList();
    await _writeCollection(_storage, fileName, all, (c) => c.toJson());
  }
}

class JsonRecurringRuleRepository implements RecurringRuleRepository {
  const JsonRecurringRuleRepository(this._storage);

  static const String fileName = 'recurring_rules.json';
  final StorageService _storage;

  @override
  Future<List<RecurringRule>> getAll() =>
      _readCollection(_storage, fileName, RecurringRule.fromJson);

  @override
  Future<RecurringRule?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(RecurringRule rule) async {
    final account = await JsonAccountRepository(
      _storage,
    ).getById(rule.accountId);
    if (account == null) {
      throw const DomainValidationException(
        field: 'accountId',
        message: 'RecurringRule references a non-existent account.',
      );
    }
    if (rule.destinationAccountId != null) {
      final dest = await JsonAccountRepository(
        _storage,
      ).getById(rule.destinationAccountId!);
      if (dest == null) {
        throw const DomainValidationException(
          field: 'destinationAccountId',
          message:
              'RecurringRule references a non-existent destination account.',
        );
      }
    }
    if (rule.ledgerId != null) {
      final ledger = await JsonLedgerRepository(
        _storage,
      ).getById(rule.ledgerId!);
      if (ledger == null) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'RecurringRule references a non-existent ledger.',
        );
      }
    }

    final all = (await getAll()).toList();
    final idx = all.indexWhere((r) => r.id == rule.id);
    if (idx >= 0) {
      all[idx] = rule;
    } else {
      all.add(rule);
    }
    await _writeCollection(_storage, fileName, all, (r) => r.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final all = (await getAll()).where((r) => r.id != id).toList();
    await _writeCollection(_storage, fileName, all, (r) => r.toJson());
  }
}

class JsonAccountingEntryRepository implements AccountingEntryRepository {
  const JsonAccountingEntryRepository(this._storage);

  static const String fileName = 'accounting_entries.json';
  final StorageService _storage;

  @override
  Future<List<AccountingEntry>> getAll() =>
      _readCollection(_storage, fileName, AccountingEntry.fromJson);

  @override
  Future<AccountingEntry?> getById(String id) async {
    final all = await getAll();
    for (final item in all) {
      if (item.id == id) return item;
    }
    return null;
  }

  @override
  Future<void> save(AccountingEntry entry) async {
    final account = await JsonAccountRepository(
      _storage,
    ).getById(entry.accountId);
    if (account == null) {
      throw const DomainValidationException(
        field: 'accountId',
        message: 'AccountingEntry references a non-existent account.',
      );
    }
    if (!AccountingEngine.isSystemLedgerId(entry.ledgerId)) {
      final ledger = await JsonLedgerRepository(
        _storage,
      ).getById(entry.ledgerId);
      if (ledger == null) {
        throw const DomainValidationException(
          field: 'ledgerId',
          message: 'AccountingEntry references a non-existent ledger.',
        );
      }
    }

    final all = (await getAll()).toList();
    final idx = all.indexWhere((e) => e.id == entry.id);
    if (idx >= 0) {
      all[idx] = entry;
    } else {
      all.add(entry);
    }
    await _writeCollection(_storage, fileName, all, (e) => e.toJson());
  }

  @override
  Future<void> delete(String id) async {
    final all = (await getAll()).where((e) => e.id != id).toList();
    await _writeCollection(_storage, fileName, all, (e) => e.toJson());
  }
}

class JsonAppSettingsRepository implements AppSettingsRepository {
  const JsonAppSettingsRepository(this._storage);

  static const String fileName = 'settings.json';
  final StorageService _storage;

  @override
  Future<AppSettings> get() async {
    final raw = await _storage.readJson(fileName);
    if (raw == null) {
      return AppSettings(updatedAt: DateTime.now().toUtc());
    }
    return AppSettings.fromJson(raw);
  }

  @override
  Future<void> save(AppSettings settings) {
    return _storage.writeJson(fileName, settings.toJson());
  }
}
