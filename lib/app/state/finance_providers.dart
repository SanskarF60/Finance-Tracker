import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_book/app/theme/theme_provider.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/ios_quick_access_service.dart';
import 'package:my_expense_book/data/local/local_notification_service.dart';
import 'package:my_expense_book/data/local/phone_contact_picker_service.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/local/serialized_task_queue.dart';
import 'package:my_expense_book/data/local/storage_factory.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/data/remote/cloud_api_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/repositories/repositories.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';
import 'package:my_expense_book/domain/services/transaction_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:uuid/uuid.dart';

/// Provides the [StorageService] instance (override in tests).
final storageServiceProvider = Provider<StorageService>((ref) {
  return createDefaultStorageService();
});

final financeBookRepositoryProvider = Provider<FinanceBookRepository>((ref) {
  return JsonFinanceBookRepository(ref.watch(storageServiceProvider));
});

final ledgerRepositoryProvider = Provider<LedgerRepository>((ref) {
  return JsonLedgerRepository(ref.watch(storageServiceProvider));
});

final accountRepositoryProvider = Provider<AccountRepository>((ref) {
  return JsonAccountRepository(ref.watch(storageServiceProvider));
});

final transactionRepositoryProvider = Provider<TransactionRepository>((ref) {
  return JsonTransactionRepository(ref.watch(storageServiceProvider));
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return JsonBudgetRepository(ref.watch(storageServiceProvider));
});

final contactRepositoryProvider = Provider<ContactRepository>((ref) {
  return JsonContactRepository(ref.watch(storageServiceProvider));
});

final recurringRuleRepositoryProvider = Provider<RecurringRuleRepository>((
  ref,
) {
  return JsonRecurringRuleRepository(ref.watch(storageServiceProvider));
});

final accountingEntryRepositoryProvider = Provider<AccountingEntryRepository>((
  ref,
) {
  return JsonAccountingEntryRepository(ref.watch(storageServiceProvider));
});

final appSettingsRepositoryProvider = Provider<AppSettingsRepository>((ref) {
  return JsonAppSettingsRepository(ref.watch(storageServiceProvider));
});

final backupServiceProvider = Provider<BackupService>((ref) {
  return BackupService(ref.watch(storageServiceProvider));
});

final cloudApiServiceProvider = Provider<CloudApiService>((ref) {
  return CloudApiService();
});

final securityServiceProvider = Provider<SecurityService>((ref) {
  return SecurityService(
    cloudApi: ref.watch(cloudApiServiceProvider),
    enforceAccountAuth: true,
  );
});

final localNotificationServiceProvider = Provider<LocalNotificationService>((
  ref,
) {
  return LocalNotificationService();
});

final iosQuickAccessServiceProvider = Provider<IosQuickAccessService>((ref) {
  final service = IosQuickAccessService();
  ref.onDispose(service.dispose);
  return service;
});

final phoneContactPickerServiceProvider = Provider<PhoneContactPickerService>((
  ref,
) {
  return const PhoneContactPickerService();
});

/// Immutable reactive snapshot of all finance data and in-memory indexes.
class FinanceState {
  FinanceState({
    required this.books,
    required this.ledgers,
    required this.accounts,
    required this.transactions,
    required this.budgets,
    required this.contacts,
    required this.recurringRules,
    required this.accountingEntries,
    required this.settings,
  }) : ledgerTree = LedgerTreeIndex(ledgers),
       transactionIndex = TransactionIndex(transactions);

  final List<FinanceBook> books;
  final List<Ledger> ledgers;
  final List<Account> accounts;
  final List<Transaction> transactions;
  final List<Budget> budgets;
  final List<Contact> contacts;
  final List<RecurringRule> recurringRules;
  final List<AccountingEntry> accountingEntries;
  final AppSettings settings;

  final LedgerTreeIndex ledgerTree;
  final TransactionIndex transactionIndex;

  FinanceBook? get activeBook {
    if (books.isEmpty) return null;
    final activeId = settings.activeBookId;
    if (activeId != null) {
      for (final b in books) {
        if (b.id == activeId) return b;
      }
    }
    return books.first;
  }
}

/// Manages initialization, reactive state, mutations, and retry handling.
class FinanceStateNotifier extends AsyncNotifier<FinanceState> {
  final SerializedTaskQueue _mutationQueue = SerializedTaskQueue();
  bool _storageInitialized = false;

  @override
  Future<FinanceState> build() async {
    return _loadAll(initializeStorage: !_storageInitialized);
  }

  Future<FinanceState> _loadAll({bool initializeStorage = false}) async {
    if (initializeStorage) {
      await ref.read(storageServiceProvider).initialize();
      _storageInitialized = true;
    }

    final settings = await ref.read(appSettingsRepositoryProvider).get();

    if (initializeStorage && settings.autoRecordRecurringOnLaunch) {
      await _recordDueOccurrencesInternal();
    }
    if (initializeStorage) {
      await _syncAccountingEntriesInternal();
    }

    final books = await ref.read(financeBookRepositoryProvider).getAll();
    final ledgers = await ref.read(ledgerRepositoryProvider).getAll();
    final accounts = await ref.read(accountRepositoryProvider).getAll();
    final transactions = await ref.read(transactionRepositoryProvider).getAll();
    final budgets = await ref.read(budgetRepositoryProvider).getAll();
    final contacts = await ref.read(contactRepositoryProvider).getAll();
    final recurringRules = await ref
        .read(recurringRuleRepositoryProvider)
        .getAll();
    final accountingEntries = await ref
        .read(accountingEntryRepositoryProvider)
        .getAll();

    _syncThemeMode(settings.themePreference);

    await ref
        .read(iosQuickAccessServiceProvider)
        .publishWidgetSnapshot(
          settings: settings,
          accounts: accounts,
          ledgers: ledgers,
          budgets: budgets,
          transactions: transactions,
        );

    return FinanceState(
      books: books,
      ledgers: ledgers,
      accounts: accounts,
      transactions: transactions,
      budgets: budgets,
      contacts: contacts,
      recurringRules: recurringRules,
      accountingEntries: accountingEntries,
      settings: settings,
    );
  }

  void _syncThemeMode(AppThemePreference pref) {
    final target = switch (pref) {
      AppThemePreference.system => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    };
    ref.read(themeModeProvider.notifier).setThemeMode(target);
  }

  /// Retries loading all state after an error.
  Future<void> retry() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() => _loadAll(initializeStorage: true));
  }

  Future<void> _mutate(Future<void> Function() action) {
    return _mutationQueue.enqueue(() async {
      await action();
      state = AsyncData(await _loadAll());
    });
  }

  Future<void> saveBook(FinanceBook book) =>
      _mutate(() => ref.read(financeBookRepositoryProvider).save(book));

  Future<void> deleteBook(String id) =>
      _mutate(() => ref.read(financeBookRepositoryProvider).delete(id));

  Future<void> saveLedger(Ledger ledger) =>
      _mutate(() => ref.read(ledgerRepositoryProvider).save(ledger));

  Future<void> deleteLedger(String id) =>
      _mutate(() => ref.read(ledgerRepositoryProvider).delete(id));

  Future<void> saveAccount(Account account) => _mutate(() async {
    await ref.read(accountRepositoryProvider).save(account);
    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    for (final entry in AccountingEngine.deriveOpeningBalanceEntries(account)) {
      await entryRepo.save(entry);
    }
  });

  Future<void> deleteAccount(String id) =>
      _mutate(() => ref.read(accountRepositoryProvider).delete(id));

  Future<void> saveTransaction(Transaction transaction) => _mutate(() async {
    await ref.read(transactionRepositoryProvider).save(transaction);
    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    for (final entry in AccountingEngine.deriveEntriesForTransaction(
      transaction,
    )) {
      await entryRepo.save(entry);
    }
    await _evaluateNotificationsInternal(
      evaluateBudgets: true,
      syncRecurring: false,
    );
  });

  /// Saves [transfer] and an optional linked [feeExpense] atomically.
  ///
  /// If saving [feeExpense] fails, [transfer] is rolled back before rethrowing.
  Future<void> saveTransferWithFee({
    required Transaction transfer,
    Transaction? feeExpense,
  }) => _mutate(() async {
    final repo = ref.read(transactionRepositoryProvider);
    await repo.save(transfer);
    if (feeExpense != null) {
      try {
        await repo.save(feeExpense);
      } catch (_) {
        await repo.delete(transfer.id);
        rethrow;
      }
    }
    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    for (final entry in AccountingEngine.deriveEntriesForTransaction(
      transfer,
    )) {
      await entryRepo.save(entry);
    }
    if (feeExpense != null) {
      for (final entry in AccountingEngine.deriveEntriesForTransaction(
        feeExpense,
      )) {
        await entryRepo.save(entry);
      }
    }
  });

  Future<void> deleteTransaction(String id) => _mutate(() async {
    await ref.read(transactionRepositoryProvider).delete(id);
    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    final existingEntries = await entryRepo.getAll();
    for (final entry in existingEntries) {
      if (entry.transactionId == id) {
        await entryRepo.delete(entry.id);
      }
    }
  });

  Future<void> saveBudget(Budget budget) => _mutate(() async {
    await ref.read(budgetRepositoryProvider).save(budget);
    await _evaluateNotificationsInternal(
      evaluateBudgets: true,
      syncRecurring: false,
    );
  });

  Future<void> deleteBudget(String id) =>
      _mutate(() => ref.read(budgetRepositoryProvider).delete(id));

  Future<void> saveContact(Contact contact) =>
      _mutate(() => ref.read(contactRepositoryProvider).save(contact));

  Future<void> deleteContact(String id) =>
      _mutate(() => ref.read(contactRepositoryProvider).delete(id));

  Future<void> saveRecurringRule(RecurringRule rule) => _mutate(() async {
    await ref.read(recurringRuleRepositoryProvider).save(rule);
    await _evaluateNotificationsInternal(
      evaluateBudgets: false,
      syncRecurring: true,
    );
  });

  Future<void> deleteRecurringRule(String id) => _mutate(() async {
    await ref.read(recurringRuleRepositoryProvider).delete(id);
    await _evaluateNotificationsInternal(
      evaluateBudgets: false,
      syncRecurring: true,
    );
  });

  /// Confirms and records a single due occurrence of [rule] at [dueDate]
  /// idempotently using [RecurringCalculator.stableOccurrenceId].
  Future<void> confirmRecurringOccurrence({
    required RecurringRule rule,
    required DateTime dueDate,
  }) => _mutate(() async {
    final txRepo = ref.read(transactionRepositoryProvider);
    final ruleRepo = ref.read(recurringRuleRepositoryProvider);
    final occurrenceId = RecurringCalculator.stableOccurrenceId(
      rule.id,
      dueDate,
    );
    final existing = await txRepo.getById(occurrenceId);
    if (existing == null) {
      await txRepo.save(
        RecurringCalculator.buildTransactionForOccurrence(rule, dueDate),
      );
    }
    final updatedRule = RecurringCalculator.advanceRuleAfterDate(rule, dueDate);
    await ruleRepo.save(updatedRule);
    await _evaluateNotificationsInternal(
      evaluateBudgets: true,
      syncRecurring: true,
    );
  });

  /// Skips a single due occurrence of [rule] at [dueDate] without recording a
  /// transaction, advancing `nextRunDate` to the following cycle.
  Future<void> skipRecurringOccurrence({
    required RecurringRule rule,
    required DateTime dueDate,
  }) => _mutate(() async {
    final updatedRule = RecurringCalculator.advanceRuleAfterDate(rule, dueDate);
    await ref.read(recurringRuleRepositoryProvider).save(updatedRule);
  });

  /// Records all currently due occurrences for active rules idempotently.
  Future<void> recordAllDueRecurringOccurrences({DateTime? asOf}) =>
      _mutate(() => _recordDueOccurrencesInternal(asOf: asOf));

  Future<void> _recordDueOccurrencesInternal({DateTime? asOf}) async {
    final ruleRepo = ref.read(recurringRuleRepositoryProvider);
    final txRepo = ref.read(transactionRepositoryProvider);
    final rules = await ruleRepo.getAll();
    if (rules.isEmpty) return;

    final existingTxIds = (await txRepo.getAll()).map((t) => t.id).toSet();
    final effectiveAsOf = asOf ?? DateTime.now().toLocal();

    for (final rule in rules) {
      if (!rule.isActive) continue;
      final dueDates = RecurringCalculator.dueOccurrencesAsOf(
        rule,
        asOf: effectiveAsOf,
      );
      if (dueDates.isEmpty) continue;

      var updatedRule = rule;
      for (final dueDate in dueDates) {
        final occurrenceId = RecurringCalculator.stableOccurrenceId(
          updatedRule.id,
          dueDate,
        );
        if (!existingTxIds.contains(occurrenceId)) {
          await txRepo.save(
            RecurringCalculator.buildTransactionForOccurrence(
              updatedRule,
              dueDate,
            ),
          );
          existingTxIds.add(occurrenceId);
        }
        updatedRule = RecurringCalculator.advanceRuleAfterDate(
          updatedRule,
          dueDate,
        );
      }
      await ruleRepo.save(updatedRule);
    }
  }

  Future<void> saveAccountingEntry(AccountingEntry entry) =>
      _mutate(() => ref.read(accountingEntryRepositoryProvider).save(entry));

  Future<void> deleteAccountingEntry(String id) =>
      _mutate(() => ref.read(accountingEntryRepositoryProvider).delete(id));

  Future<void> saveSettings(AppSettings settings) =>
      _mutate(() => ref.read(appSettingsRepositoryProvider).save(settings));

  /// Drains pending iOS App Intent / Shortcut operations from the durable
  /// native-to-Flutter queue idempotently.
  ///
  /// Respects [AppSettings.appLockEnabled]: when app lock is active, operations
  /// are held in the durable queue until [isAppUnlocked] is `true`.
  Future<int> syncIosQuickAccessOperations({bool isAppUnlocked = false}) {
    return _mutationQueue.enqueue(() async {
      final settings = await ref.read(appSettingsRepositoryProvider).get();
      if (settings.appLockEnabled && !isAppUnlocked) {
        return 0;
      }
      final accounts = await ref.read(accountRepositoryProvider).getAll();
      final ledgers = await ref.read(ledgerRepositoryProvider).getAll();
      final applied = await ref
          .read(iosQuickAccessServiceProvider)
          .drainPendingOperations(
            transactionRepo: ref.read(transactionRepositoryProvider),
            accountingEntryRepo: ref.read(accountingEntryRepositoryProvider),
            settings: settings,
            accounts: accounts,
            ledgers: ledgers,
          );
      if (applied > 0) {
        state = AsyncData(await _loadAll());
      }
      return applied;
    });
  }

  /// Updates notification preferences, requesting OS notification permission
  /// ONLY when enabling a reminder/alert feature.
  ///
  /// Returns `false` without changing settings if permission is denied.
  Future<bool> setNotificationPreference({
    bool? dailyReminderEnabled,
    int? dailyReminderHour,
    int? dailyReminderMinute,
    bool? recurringReminderEnabled,
    bool? budgetAlertsEnabled,
    bool? backupReminderEnabled,
    bool? genericNotificationContent,
  }) async {
    final enabling =
        dailyReminderEnabled == true ||
        recurringReminderEnabled == true ||
        budgetAlertsEnabled == true ||
        backupReminderEnabled == true;
    final notificationService = ref.read(localNotificationServiceProvider);
    if (enabling) {
      final granted = await notificationService.requestPermission();
      if (!granted) {
        return false;
      }
    }

    await _mutate(() async {
      final settingsRepo = ref.read(appSettingsRepositoryProvider);
      final current = await settingsRepo.get();
      final updated = current.copyWith(
        dailyReminderEnabled:
            dailyReminderEnabled ?? current.dailyReminderEnabled,
        dailyReminderHour: dailyReminderHour ?? current.dailyReminderHour,
        dailyReminderMinute: dailyReminderMinute ?? current.dailyReminderMinute,
        recurringReminderEnabled:
            recurringReminderEnabled ?? current.recurringReminderEnabled,
        budgetAlertsEnabled: budgetAlertsEnabled ?? current.budgetAlertsEnabled,
        backupReminderEnabled:
            backupReminderEnabled ?? current.backupReminderEnabled,
        genericNotificationContent:
            genericNotificationContent ?? current.genericNotificationContent,
        updatedAt: DateTime.now().toUtc(),
      );
      await settingsRepo.save(updated);

      final recurringRules = await ref
          .read(recurringRuleRepositoryProvider)
          .getAll();
      await notificationService.syncSchedules(
        settings: updated,
        recurringRules: recurringRules,
      );
      if (updated.budgetAlertsEnabled) {
        await _evaluateNotificationsInternal(
          evaluateBudgets: true,
          syncRecurring: false,
        );
      }
    });
    return true;
  }

  Future<void> _evaluateNotificationsInternal({
    required bool evaluateBudgets,
    required bool syncRecurring,
  }) async {
    final settingsRepo = ref.read(appSettingsRepositoryProvider);
    final settings = await settingsRepo.get();
    final notificationService = ref.read(localNotificationServiceProvider);

    if (syncRecurring && settings.recurringReminderEnabled) {
      final recurringRules = await ref
          .read(recurringRuleRepositoryProvider)
          .getAll();
      await notificationService.syncSchedules(
        settings: settings,
        recurringRules: recurringRules,
      );
    }

    if (evaluateBudgets && settings.budgetAlertsEnabled) {
      final budgets = await ref.read(budgetRepositoryProvider).getAll();
      if (budgets.isEmpty) return;
      final ledgers = await ref.read(ledgerRepositoryProvider).getAll();
      final transactions = await ref
          .read(transactionRepositoryProvider)
          .getAll();
      final updatedKeys = await notificationService.evaluateBudgetAlerts(
        settings: settings,
        budgets: budgets,
        tree: LedgerTreeIndex(ledgers),
        transactions: transactions,
      );
      if (updatedKeys.length != settings.notifiedAlertKeys.length) {
        await settingsRepo.save(
          settings.copyWith(
            notifiedAlertKeys: updatedKeys,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
      }
    }
  }

  /// Idempotently migrates existing accounts and transactions to balanced
  /// [AccountingEntry] pairs without double-posting existing records.
  Future<void> syncAccountingEntries() =>
      _mutate(_syncAccountingEntriesInternal);

  /// Restores all financial data from a validated [BackupPreview] with a
  /// pre-restore recovery snapshot and transactional rollback.
  Future<BackupMetadata> restoreFromBackupPreview(BackupPreview preview) {
    return _mutationQueue.enqueue(() async {
      final snapshot = await ref
          .read(backupServiceProvider)
          .restoreFromPreview(preview);
      state = AsyncData(await _loadAll());
      return snapshot;
    });
  }

  /// Restores all financial data from a downloaded cloud backup payload.
  Future<BackupMetadata> restoreFromCloudPayload(Map<String, dynamic> payload) {
    return _mutationQueue.enqueue(() async {
      final snapshot = await ref
          .read(backupServiceProvider)
          .restoreFromCloudPayload(payload);
      state = AsyncData(await _loadAll());
      return snapshot;
    });
  }

  /// Deletes all financial data, internal recovery copies/backups, and
  /// platform-secured PINs, resetting settings to a clean state.
  Future<void> deleteAllData() {
    return _mutationQueue.enqueue(() async {
      final storage = ref.read(storageServiceProvider);
      final backupService = ref.read(backupServiceProvider);

      // Delete internal recovery snapshots and local backups
      final backups = await backupService.listLocalBackups();
      for (final b in backups) {
        await storage.deleteFile('backups/${b.id}.json');
      }
      await storage.deleteFile('backups/index.json');

      // Clear all transaction partitions
      final partitions = await storage.listTransactionPartitions();
      final writes = <String, Map<String, dynamic>>{
        JsonFinanceBookRepository.fileName: {'items': const <dynamic>[]},
        JsonLedgerRepository.fileName: {'items': const <dynamic>[]},
        JsonAccountRepository.fileName: {'items': const <dynamic>[]},
        JsonBudgetRepository.fileName: {'items': const <dynamic>[]},
        JsonContactRepository.fileName: {'items': const <dynamic>[]},
        JsonRecurringRuleRepository.fileName: {'items': const <dynamic>[]},
        JsonAccountingEntryRepository.fileName: {'items': const <dynamic>[]},
        JsonAppSettingsRepository.fileName: AppSettings(
          updatedAt: DateTime.now().toUtc(),
        ).toJson(),
      };
      for (final pKey in partitions) {
        writes['transactions/$pKey.json'] = {'items': const <dynamic>[]};
      }

      final manifest = await storage.readManifest();
      await storage.writeBatch(writes);
      await storage.writeManifest(
        manifest.copyWith(
          transactionPartitions: const [],
          updatedAt: DateTime.now().toUtc(),
        ),
      );

      await ref.read(securityServiceProvider).clearPin();
      await ref.read(localNotificationServiceProvider).cancelAll();
      state = AsyncData(await _loadAll());
    });
  }

  /// Posts an explicit advanced accounting operation (asset acquisition, loan,
  /// owner contribution/withdrawal, receivable, or payable) with equal debits
  /// and credits.
  Future<void> postAdvancedAccountingOperation({
    required AccountingOperationType operationType,
    required String primaryAccountId,
    String? secondaryAccountId,
    String? contactId,
    required int amountMinor,
    required String currencyCode,
    required DateTime entryDate,
    String? memo,
  }) => _mutate(() async {
    final opId = const Uuid().v4();
    final entries = AccountingEngine.buildOperationEntries(
      operationId: opId,
      operationType: operationType,
      primaryAccountId: primaryAccountId,
      secondaryAccountId: secondaryAccountId,
      contactId: contactId,
      amountMinor: amountMinor,
      currencyCode: currencyCode,
      entryDate: entryDate,
      memo: memo,
    );
    if (!AccountingEngine.verifyBalanced(entries)) {
      throw StateError('Accounting operation debits and credits must balance.');
    }

    // For account-moving operations, also record a transfer so account
    // balances and double-entry ledger stay consistent.
    if (secondaryAccountId != null &&
        secondaryAccountId != primaryAccountId &&
        (operationType == AccountingOperationType.assetAcquisition ||
            operationType == AccountingOperationType.loanReceived ||
            operationType == AccountingOperationType.loanRepayment)) {
      final now = DateTime.now().toUtc();
      final fromId = operationType == AccountingOperationType.loanReceived
          ? secondaryAccountId
          : primaryAccountId;
      final toId = operationType == AccountingOperationType.loanReceived
          ? primaryAccountId
          : secondaryAccountId;
      await ref
          .read(transactionRepositoryProvider)
          .save(
            Transaction(
              id: const Uuid().v4(),
              type: TransactionType.transfer,
              amountMinor: amountMinor,
              currencyCode: currencyCode,
              accountId: fromId,
              destinationAccountId: toId,
              transactionDate: entryDate,
              note: memo ?? operationType.label,
              createdAt: now,
              updatedAt: now,
            ),
          );
    }

    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    for (final entry in entries) {
      await entryRepo.save(entry);
    }
  });

  Future<void> _syncAccountingEntriesInternal() async {
    final accounts = await ref.read(accountRepositoryProvider).getAll();
    final txs = await ref.read(transactionRepositoryProvider).getAll();
    if (accounts.isEmpty && txs.isEmpty) return;

    final entryRepo = ref.read(accountingEntryRepositoryProvider);
    final existingIds = (await entryRepo.getAll()).map((e) => e.id).toSet();

    for (final acc in accounts) {
      for (final entry in AccountingEngine.deriveOpeningBalanceEntries(acc)) {
        if (!existingIds.contains(entry.id)) {
          await entryRepo.save(entry);
          existingIds.add(entry.id);
        }
      }
    }

    for (final tx in txs) {
      for (final entry in AccountingEngine.deriveEntriesForTransaction(tx)) {
        if (!existingIds.contains(entry.id)) {
          await entryRepo.save(entry);
          existingIds.add(entry.id);
        }
      }
    }
  }

  /// Records a non-empty search query in local recent searches (max 10).
  Future<void> recordRecentSearch(String rawQuery) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return;
    final current =
        state.asData?.value.settings ??
        await ref.read(appSettingsRepositoryProvider).get();
    final lower = trimmed.toLowerCase();
    final updated = [
      trimmed,
      ...current.recentSearches.where((s) => s.toLowerCase() != lower),
    ].take(10).toList();
    await saveSettings(
      current.copyWith(
        recentSearches: updated,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Clears all persisted recent search queries.
  Future<void> clearRecentSearches() async {
    final current =
        state.asData?.value.settings ??
        await ref.read(appSettingsRepositoryProvider).get();
    if (current.recentSearches.isEmpty) return;
    await saveSettings(
      current.copyWith(
        recentSearches: const [],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }
}

final financeStateProvider =
    AsyncNotifierProvider<FinanceStateNotifier, FinanceState>(
      FinanceStateNotifier.new,
      retry: (retryCount, error) => null,
    );

/// Derived account balances (`accountId -> minorUnits`), never persisted.
final accountBalancesProvider = Provider<Map<String, int>>((ref) {
  final state = ref.watch(financeStateProvider).asData?.value;
  if (state == null) return const {};
  return FinancialCalculator.allAccountBalancesMinor(
    state.accounts,
    state.transactions,
  );
});

/// Derived ledger spending rollup (`ledgerId -> minorUnits`), never persisted.
final ledgerSpendingProvider = Provider.family<int, String>((ref, ledgerId) {
  final state = ref.watch(financeStateProvider).asData?.value;
  if (state == null) return 0;
  return FinancialCalculator.ledgerSpendingMinor(
    ledgerId,
    state.ledgerTree,
    state.transactions,
  );
});

/// Derived total income in minor units across all recorded transactions.
final totalIncomeProvider = Provider<int>((ref) {
  final state = ref.watch(financeStateProvider).asData?.value;
  if (state == null) return 0;
  return FinancialCalculator.totalIncomeMinor(state.transactions);
});

/// Derived total expense in minor units across all recorded transactions.
final totalExpenseProvider = Provider<int>((ref) {
  final state = ref.watch(financeStateProvider).asData?.value;
  if (state == null) return 0;
  return FinancialCalculator.totalExpenseMinor(state.transactions);
});

/// Derived net worth in minor units across all accounts and transactions.
final netWorthProvider = Provider<int>((ref) {
  final state = ref.watch(financeStateProvider).asData?.value;
  if (state == null) return 0;
  return FinancialCalculator.netWorthMinor(state.accounts, state.transactions);
});
