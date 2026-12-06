import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/ios_quick_access_service.dart';
import 'package:my_expense_book/data/local/local_notification_service.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FakeQuickAccessAdapter implements QuickAccessPlatformAdapter {
  final List<Map<String, dynamic>> publishedSnapshots = [];
  final List<Map<String, dynamic>> pendingOps = [];
  final List<String> acknowledgedIds = [];
  String? initialDeepLink;
  final StreamController<String> _deepLinkController =
      StreamController<String>.broadcast();

  void emitDeepLink(String url) => _deepLinkController.add(url);

  @override
  Future<void> writeWidgetSnapshot(Map<String, dynamic> snapshotJson) async {
    publishedSnapshots.add(snapshotJson);
  }

  @override
  Future<List<Map<String, dynamic>>> readPendingOperations() async {
    return List<Map<String, dynamic>>.from(pendingOps);
  }

  @override
  Future<void> acknowledgeOperation(String operationId) async {
    acknowledgedIds.add(operationId);
    pendingOps.removeWhere((op) => op['operationId'] == operationId);
  }

  @override
  Future<String?> getInitialDeepLink() async {
    final link = initialDeepLink;
    initialDeepLink = null;
    return link;
  }

  @override
  Stream<String> get deepLinks => _deepLinkController.stream;

  @override
  void dispose() {
    _deepLinkController.close();
  }
}

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _NoOpNotificationAdapter implements LocalNotificationAdapter {
  @override
  Future<void> cancel(int id) async {}

  @override
  Future<void> cancelAll() async {}

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> schedule(LocalNotificationMessage message) async {}

  @override
  Future<void> show(LocalNotificationMessage message) async {}
}

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 20, 12);

  group('Part 27 — iOS Quick Access, App Intents Queue & Deep Links', () {
    late InMemoryStorageService storage;
    late _FakeQuickAccessAdapter adapter;
    late IosQuickAccessService quickAccessService;
    late SecurityService security;
    late LocalNotificationService notificationService;

    setUp(() async {
      storage = InMemoryStorageService();
      await storage.initialize();
      adapter = _FakeQuickAccessAdapter();
      quickAccessService = IosQuickAccessService(adapter: adapter);
      security = SecurityService(store: _InMemorySecureStore());
      notificationService = LocalNotificationService(
        adapter: _NoOpNotificationAdapter(),
      );
    });

    List<dynamic> overrides() => [
      storageServiceProvider.overrideWithValue(storage),
      financeBookRepositoryProvider.overrideWithValue(
        JsonFinanceBookRepository(storage),
      ),
      ledgerRepositoryProvider.overrideWithValue(JsonLedgerRepository(storage)),
      accountRepositoryProvider.overrideWithValue(
        JsonAccountRepository(storage),
      ),
      transactionRepositoryProvider.overrideWithValue(
        JsonTransactionRepository(storage),
      ),
      budgetRepositoryProvider.overrideWithValue(JsonBudgetRepository(storage)),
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
      backupServiceProvider.overrideWithValue(BackupService(storage)),
      securityServiceProvider.overrideWithValue(security),
      localNotificationServiceProvider.overrideWithValue(notificationService),
      iosQuickAccessServiceProvider.overrideWithValue(quickAccessService),
    ];

    test(
      'ingests durable queue idempotently, rejects duplicates/invalid ops, and derives accounting entries',
      () async {
        final accountId = uuid.v4();
        final expenseLedgerId = uuid.v4();
        final op1Id = uuid.v4();

        await JsonAccountRepository(storage).save(
          Account(
            id: accountId,
            name: 'Cash',
            type: AccountType.cash,
            currencyCode: 'INR',
            openingBalanceMinor: 50000,
            openingDate: now,
          ),
        );
        await JsonLedgerRepository(storage).save(
          Ledger(
            id: expenseLedgerId,
            name: 'Coffee',
            type: LedgerType.expense,
            icon: 'coffee',
            color: 0xFF795548,
            createdAt: now,
            updatedAt: now,
          ),
        );

        adapter.pendingOps.addAll([
          {
            'operationId': op1Id,
            'type': 'expense',
            'amountMinor': 15000,
            'currencyCode': 'INR',
            'ledgerName': 'Coffee',
            'note': 'Latte',
            'createdAt': now.toIso8601String(),
            'source': 'app_intent',
          },
          // Invalid negative amount should be ignored
          {
            'operationId': uuid.v4(),
            'type': 'expense',
            'amountMinor': -500,
            'currencyCode': 'INR',
            'createdAt': now.toIso8601String(),
          },
        ]);

        final txRepo = InMemoryTransactionRepository();
        final entryRepo = InMemoryAccountingEntryRepository();
        final settings = AppSettings(
          defaultCurrencyCode: 'INR',
          defaultAccountId: accountId,
          updatedAt: now,
        );

        final firstCount = await quickAccessService.drainPendingOperations(
          transactionRepo: txRepo,
          accountingEntryRepo: entryRepo,
          settings: settings,
          accounts: await JsonAccountRepository(storage).getAll(),
          ledgers: await JsonLedgerRepository(storage).getAll(),
        );
        expect(firstCount, 1);
        expect(adapter.acknowledgedIds, [op1Id]);

        final txs = await txRepo.getAll();
        expect(txs.length, 1);
        expect(txs.first.id, op1Id);
        expect(txs.first.ledgerId, expenseLedgerId);

        final entries = await entryRepo.getAll();
        expect(entries.length, 2);

        // Replay the same operationId -> must NOT double-post
        adapter.pendingOps.add({
          'operationId': op1Id,
          'type': 'expense',
          'amountMinor': 15000,
          'currencyCode': 'INR',
          'createdAt': now.toIso8601String(),
        });
        final secondCount = await quickAccessService.drainPendingOperations(
          transactionRepo: txRepo,
          accountingEntryRepo: entryRepo,
          settings: settings,
          accounts: await JsonAccountRepository(storage).getAll(),
          ledgers: await JsonLedgerRepository(storage).getAll(),
        );
        expect(secondCount, 0);
        expect((await txRepo.getAll()).length, 1);
      },
    );

    test(
      'redacts sensitive budget amounts in widget snapshot when appLockEnabled or hideAmountsInAppSwitcher is true',
      () {
        final ledgerId = uuid.v4();
        final accountId = uuid.v4();
        final ledger = Ledger(
          id: ledgerId,
          name: 'Travel',
          type: LedgerType.expense,
          icon: 'flight',
          color: 0xFF1E88E5,
          createdAt: now,
          updatedAt: now,
        );
        final account = Account(
          id: accountId,
          name: 'Bank',
          type: AccountType.bank,
          currencyCode: 'INR',
          openingBalanceMinor: 0,
          openingDate: now,
        );
        final budget = Budget(
          id: uuid.v4(),
          ledgerId: ledgerId,
          amountMinor: 100000,
          periodType: BudgetPeriodType.monthly,
          startDate: DateTime.utc(2026, 7, 1),
          endDate: DateTime.utc(2026, 7, 31, 23, 59, 59),
        );

        final publicSnapshot = IosQuickAccessService.buildWidgetSnapshot(
          settings: AppSettings(
            defaultCurrencyCode: 'INR',
            appLockEnabled: false,
            hideAmountsInAppSwitcher: false,
            updatedAt: now,
          ),
          accounts: [account],
          ledgers: [ledger],
          budgets: [budget],
          transactions: const [],
          referenceDate: DateTime.utc(2026, 7, 15),
        );
        expect(publicSnapshot['budgetSummary']['isHidden'], isFalse);
        expect(publicSnapshot['budgetSummary']['allocatedMinor'], 100000);
        expect(publicSnapshot['budgetSummary']['ledgerName'], 'Travel');

        final lockedSnapshot = IosQuickAccessService.buildWidgetSnapshot(
          settings: AppSettings(
            defaultCurrencyCode: 'INR',
            appLockEnabled: true,
            hideAmountsInAppSwitcher: true,
            updatedAt: now,
          ),
          accounts: [account],
          ledgers: [ledger],
          budgets: [budget],
          transactions: const [],
          referenceDate: DateTime.utc(2026, 7, 15),
        );
        expect(lockedSnapshot['appLockEnabled'], isTrue);
        expect(lockedSnapshot['budgetSummary']['isHidden'], isTrue);
        expect(lockedSnapshot['budgetSummary']['allocatedMinor'], isNull);
        expect(lockedSnapshot['budgetSummary']['ledgerName'], 'Budget Summary');
      },
    );

    test('parses quick-access deep links into GoRouter routes', () {
      expect(
        IosQuickAccessService.parseDeepLinkToRoute(
          'myexpensebook://quick-add?type=expense',
        ),
        '/quick-add?type=expense',
      );
      expect(
        IosQuickAccessService.parseDeepLinkToRoute(
          'myexpensebook://quick-add?type=income',
        ),
        '/quick-add?type=income',
      );
      expect(
        IosQuickAccessService.parseDeepLinkToRoute('myexpensebook://budgets'),
        '/budgets',
      );
      expect(
        IosQuickAccessService.parseDeepLinkToRoute('https://evil.example/x'),
        isNull,
      );
    });

    testWidgets(
      'navigates to QuickEntrySheet via deep link and blocks with AppLockGate when locked',
      (tester) async {
        await JsonFinanceBookRepository(storage).save(
          FinanceBook(
            id: uuid.v4(),
            name: 'Personal',
            type: BookType.personal,
            currencyCode: 'INR',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await JsonAppSettingsRepository(storage).save(
          AppSettings(
            defaultCurrencyCode: 'INR',
            appLockEnabled: false,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: const MyExpenseBookApp(),
          ),
        );
        await tester.pumpAndSettle();

        adapter.emitDeepLink('myexpensebook://quick-add?type=income');
        await tester.pumpAndSettle();

        final sheet = tester.widget<QuickEntrySheet>(
          find.byType(QuickEntrySheet),
        );
        expect(sheet.initialType, TransactionType.income);
      },
    );

    testWidgets(
      'keeps AppLockGate locked when a quick-access deep link arrives while locked',
      (tester) async {
        await security.setPin('1234');
        await JsonFinanceBookRepository(storage).save(
          FinanceBook(
            id: uuid.v4(),
            name: 'Personal',
            type: BookType.personal,
            currencyCode: 'INR',
            createdAt: now,
            updatedAt: now,
          ),
        );
        await JsonAppSettingsRepository(storage).save(
          AppSettings(
            defaultCurrencyCode: 'INR',
            appLockEnabled: true,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: const MyExpenseBookApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('App Locked'), findsOneWidget);

        adapter.emitDeepLink('myexpensebook://quick-add?type=expense');
        await tester.pumpAndSettle();
        expect(find.text('App Locked'), findsOneWidget);
      },
    );

    testWidgets(
      'displays manual iPhone Back Tap instructions in SettingsScreen without claiming programmatic control',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const SettingsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final backTapTile = find.text('iPhone Back Tap & Siri Shortcuts');
        await tester.scrollUntilVisible(
          backTapTile,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(backTapTile);
        await tester.pumpAndSettle();

        expect(find.text('Assign Add Expense to Back Tap'), findsOneWidget);
        expect(
          find.textContaining('apps cannot configure it automatically'),
          findsOneWidget,
        );
        expect(
          find.textContaining('Accessibility > Touch > Back Tap'),
          findsOneWidget,
        );
      },
    );
  });
}
