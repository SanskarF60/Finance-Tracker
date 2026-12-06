import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/repositories/repositories.dart';

class InMemoryStorageService implements StorageService {
  StorageManifest _manifest = StorageManifest(
    schemaVersion: StorageManifest.currentSchemaVersion,
    createdAt: DateTime.now().toUtc(),
    updatedAt: DateTime.now().toUtc(),
  );
  final Map<String, Map<String, dynamic>> _files = {};

  @override
  Future<void> initialize() async {}

  @override
  Future<StorageManifest> readManifest() async => _manifest;

  @override
  Future<void> writeManifest(StorageManifest manifest) async =>
      _manifest = manifest;

  @override
  Future<Map<String, dynamic>?> readJson(String relativePath) async =>
      _files[relativePath];

  @override
  Future<Map<String, dynamic>> readJsonRequired(String relativePath) async =>
      _files[relativePath] ?? {};

  @override
  Future<void> writeJson(
    String relativePath,
    Map<String, dynamic> data,
  ) async => _files[relativePath] = data;

  @override
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes) async =>
      _files.addAll(writes);

  @override
  Future<void> deleteFile(String relativePath) async =>
      _files.remove(relativePath);

  @override
  Future<bool> exists(String relativePath) async =>
      _files.containsKey(relativePath);

  @override
  Future<Map<String, dynamic>?> recoverFromSnapshot(
    String relativePath,
  ) async => null;

  @override
  Future<Map<String, dynamic>?> readTransactionPartition(
    int year,
    int month,
  ) async =>
      _files['transactions/$year-${month.toString().padLeft(2, '0')}.json'];

  @override
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  ) async =>
      _files['transactions/$year-${month.toString().padLeft(2, '0')}.json'] =
          data;

  @override
  Future<List<String>> listTransactionPartitions() async => const [];
}

class InMemoryFinanceBookRepository implements FinanceBookRepository {
  final Map<String, FinanceBook> _items = {};

  @override
  Future<List<FinanceBook>> getAll() async => _items.values.toList();

  @override
  Future<FinanceBook?> getById(String id) async => _items[id];

  @override
  Future<void> save(FinanceBook book) async => _items[book.id] = book;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryLedgerRepository implements LedgerRepository {
  final Map<String, Ledger> _items = {};

  @override
  Future<List<Ledger>> getAll() async => _items.values.toList();

  @override
  Future<Ledger?> getById(String id) async => _items[id];

  @override
  Future<void> save(Ledger ledger) async => _items[ledger.id] = ledger;

  @override
  Future<void> saveAll(List<Ledger> ledgers) async {
    _items.clear();
    for (final l in ledgers) {
      _items[l.id] = l;
    }
  }

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryAccountRepository implements AccountRepository {
  final Map<String, Account> _items = {};

  @override
  Future<List<Account>> getAll() async => _items.values.toList();

  @override
  Future<Account?> getById(String id) async => _items[id];

  @override
  Future<void> save(Account account) async => _items[account.id] = account;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryTransactionRepository implements TransactionRepository {
  final Map<String, Transaction> _items = {};

  @override
  Future<List<Transaction>> getAll() async => _items.values.toList();

  @override
  Future<Transaction?> getById(String id) async => _items[id];

  @override
  Future<void> save(Transaction transaction) async =>
      _items[transaction.id] = transaction;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryBudgetRepository implements BudgetRepository {
  final Map<String, Budget> _items = {};

  @override
  Future<List<Budget>> getAll() async => _items.values.toList();

  @override
  Future<Budget?> getById(String id) async => _items[id];

  @override
  Future<void> save(Budget budget) async => _items[budget.id] = budget;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryContactRepository implements ContactRepository {
  final Map<String, Contact> _items = {};

  @override
  Future<List<Contact>> getAll() async => _items.values.toList();

  @override
  Future<Contact?> getById(String id) async => _items[id];

  @override
  Future<void> save(Contact contact) async => _items[contact.id] = contact;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryRecurringRuleRepository implements RecurringRuleRepository {
  final Map<String, RecurringRule> _items = {};

  @override
  Future<List<RecurringRule>> getAll() async => _items.values.toList();

  @override
  Future<RecurringRule?> getById(String id) async => _items[id];

  @override
  Future<void> save(RecurringRule rule) async => _items[rule.id] = rule;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryAccountingEntryRepository implements AccountingEntryRepository {
  final Map<String, AccountingEntry> _items = {};

  @override
  Future<List<AccountingEntry>> getAll() async => _items.values.toList();

  @override
  Future<AccountingEntry?> getById(String id) async => _items[id];

  @override
  Future<void> save(AccountingEntry entry) async => _items[entry.id] = entry;

  @override
  Future<void> delete(String id) async => _items.remove(id);
}

class InMemoryAppSettingsRepository implements AppSettingsRepository {
  AppSettings _settings = AppSettings(updatedAt: DateTime.now().toUtc());

  @override
  Future<AppSettings> get() async => _settings;

  @override
  Future<void> save(AppSettings settings) async => _settings = settings;
}
