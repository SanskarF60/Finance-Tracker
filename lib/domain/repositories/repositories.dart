import 'package:my_expense_book/domain/entities/entities.dart';

abstract interface class FinanceBookRepository {
  Future<List<FinanceBook>> getAll();
  Future<FinanceBook?> getById(String id);
  Future<void> save(FinanceBook book);
  Future<void> delete(String id);
}

abstract interface class LedgerRepository {
  Future<List<Ledger>> getAll();
  Future<Ledger?> getById(String id);
  Future<void> save(Ledger ledger);
  Future<void> saveAll(List<Ledger> ledgers);
  Future<void> delete(String id);
}

abstract interface class AccountRepository {
  Future<List<Account>> getAll();
  Future<Account?> getById(String id);
  Future<void> save(Account account);
  Future<void> delete(String id);
}

abstract interface class TransactionRepository {
  Future<List<Transaction>> getAll();
  Future<Transaction?> getById(String id);
  Future<void> save(Transaction transaction);
  Future<void> delete(String id);
}

abstract interface class BudgetRepository {
  Future<List<Budget>> getAll();
  Future<Budget?> getById(String id);
  Future<void> save(Budget budget);
  Future<void> delete(String id);
}

abstract interface class ContactRepository {
  Future<List<Contact>> getAll();
  Future<Contact?> getById(String id);
  Future<void> save(Contact contact);
  Future<void> delete(String id);
}

abstract interface class RecurringRuleRepository {
  Future<List<RecurringRule>> getAll();
  Future<RecurringRule?> getById(String id);
  Future<void> save(RecurringRule rule);
  Future<void> delete(String id);
}

abstract interface class AccountingEntryRepository {
  Future<List<AccountingEntry>> getAll();
  Future<AccountingEntry?> getById(String id);
  Future<void> save(AccountingEntry entry);
  Future<void> delete(String id);
}

abstract interface class AppSettingsRepository {
  Future<AppSettings> get();
  Future<void> save(AppSettings settings);
}
