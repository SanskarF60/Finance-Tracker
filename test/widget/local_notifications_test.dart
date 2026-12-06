import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/local_notification_service.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FakeNotificationAdapter implements LocalNotificationAdapter {
  _FakeNotificationAdapter({this.permissionGranted = true});

  bool permissionGranted;
  int permissionRequests = 0;
  final List<LocalNotificationMessage> shown = [];
  final Map<int, LocalNotificationMessage> scheduled = {};
  final List<int> cancelledIds = [];
  int cancelAllCalls = 0;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<void> show(LocalNotificationMessage message) async {
    shown.add(message);
  }

  @override
  Future<void> schedule(LocalNotificationMessage message) async {
    scheduled[message.id] = message;
  }

  @override
  Future<void> cancel(int id) async {
    scheduled.remove(id);
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {
    scheduled.clear();
    cancelAllCalls++;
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

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 20, 12);

  group('Part 26 — LocalNotificationService & Settings/Navigation', () {
    late InMemoryStorageService storage;
    late _FakeNotificationAdapter adapter;
    late LocalNotificationService notificationService;
    late SecurityService security;

    setUp(() async {
      storage = InMemoryStorageService();
      await storage.initialize();
      adapter = _FakeNotificationAdapter(permissionGranted: true);
      notificationService = LocalNotificationService(adapter: adapter);
      security = SecurityService(store: _InMemorySecureStore());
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
    ];

    testWidgets(
      'denied permission prevents enabling reminder and shows SnackBar in SettingsScreen',
      (tester) async {
        adapter.permissionGranted = false;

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

        final dailySwitch = find.widgetWithText(
          SwitchListTile,
          'Daily Expense Reminder',
        );
        await tester.scrollUntilVisible(
          dailySwitch,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(dailySwitch);
        await tester.pumpAndSettle();

        expect(adapter.permissionRequests, 1);
        expect(adapter.scheduled, isEmpty);
        expect(
          find.text(
            'Notification permission was denied. Enable it in device settings to receive reminders.',
          ),
          findsOneWidget,
        );

        final saved = await JsonAppSettingsRepository(storage).get();
        expect(saved.dailyReminderEnabled, isFalse);
      },
    );

    test(
      'uses generic privacy-safe notification content by default and deduplicates budget alerts',
      () async {
        final ledgerId = uuid.v4();
        final accountId = uuid.v4();
        final ledger = Ledger(
          id: ledgerId,
          name: 'Confidential Marketing',
          type: LedgerType.expense,
          icon: 'category',
          color: 0xFF1E88E5,
          createdAt: now,
          updatedAt: now,
        );
        final budget = Budget(
          id: uuid.v4(),
          ledgerId: ledgerId,
          amountMinor: 100000, // ₹1,000.00
          periodType: BudgetPeriodType.monthly,
          startDate: DateTime.utc(2026, 7, 1),
          endDate: DateTime.utc(2026, 7, 31, 23, 59, 59),
        );

        final tree = LedgerTreeIndex([ledger]);
        final settings = AppSettings(
          budgetAlertsEnabled: true,
          genericNotificationContent: true,
          updatedAt: now,
        );

        // 85% spent -> triggers threshold (80%) alert once with generic text
        final tx1 = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 85000,
          currencyCode: 'INR',
          accountId: accountId,
          ledgerId: ledgerId,
          transactionDate: DateTime.utc(2026, 7, 10),
          createdAt: now,
          updatedAt: now,
        );

        final keysAfterFirst = await notificationService.evaluateBudgetAlerts(
          settings: settings,
          budgets: [budget],
          tree: tree,
          transactions: [tx1],
          referenceDate: DateTime.utc(2026, 7, 15),
        );

        expect(adapter.shown.length, 1);
        expect(adapter.shown.first.title, 'Budget Alert');
        expect(adapter.shown.first.body.contains('Confidential'), isFalse);
        expect(adapter.shown.first.body.contains('850'), isFalse);
        expect(keysAfterFirst.length, 1);

        // Re-evaluating with same keys does NOT duplicate
        final keysAfterRepeat = await notificationService.evaluateBudgetAlerts(
          settings: settings.copyWith(notifiedAlertKeys: keysAfterFirst),
          budgets: [budget],
          tree: tree,
          transactions: [tx1],
          referenceDate: DateTime.utc(2026, 7, 16),
        );
        expect(adapter.shown.length, 1);
        expect(keysAfterRepeat.length, 1);

        // Crossing 100% triggers exceeded alert once
        final tx2 = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 20000,
          currencyCode: 'INR',
          accountId: accountId,
          ledgerId: ledgerId,
          transactionDate: DateTime.utc(2026, 7, 18),
          createdAt: now,
          updatedAt: now,
        );
        final keysAfterExceed = await notificationService.evaluateBudgetAlerts(
          settings: settings.copyWith(notifiedAlertKeys: keysAfterRepeat),
          budgets: [budget],
          tree: tree,
          transactions: [tx1, tx2],
          referenceDate: DateTime.utc(2026, 7, 19),
        );
        expect(adapter.shown.length, 2);
        expect(adapter.shown.last.title, 'Budget Limit Reached');
        expect(keysAfterExceed.length, 2);
      },
    );

    test(
      'disabling reminders cancels scheduled notifications and caps recurring schedules at 32',
      () async {
        final accountId = uuid.v4();
        final ledgerId = uuid.v4();
        final rules = List<RecurringRule>.generate(40, (i) {
          return RecurringRule(
            id: uuid.v4(),
            name: 'Rent $i',
            transactionType: TransactionType.expense,
            amountMinor: 10000,
            currencyCode: 'INR',
            accountId: accountId,
            ledgerId: ledgerId,
            frequency: RecurringFrequency.monthly,
            startDate: DateTime(2026, 7, 1),
            nextRunDate: DateTime(2026, 7, 25).add(Duration(days: i % 5)),
            isActive: true,
            createdAt: now,
            updatedAt: now,
          );
        });

        final enabledSettings = AppSettings(
          dailyReminderEnabled: true,
          dailyReminderHour: 20,
          dailyReminderMinute: 30,
          recurringReminderEnabled: true,
          backupReminderEnabled: true,
          genericNotificationContent: true,
          updatedAt: now,
        );

        await notificationService.syncSchedules(
          settings: enabledSettings,
          recurringRules: rules,
          nowLocal: DateTime(2026, 7, 20, 10),
        );

        // 1 daily + 1 backup + max 32 recurring = 34
        expect(adapter.scheduled.length, 34);
        expect(
          adapter.scheduled[LocalNotificationService.dailyReminderId],
          isNotNull,
        );
        expect(
          adapter.scheduled[LocalNotificationService.backupReminderId],
          isNotNull,
        );

        // Disable all reminders -> cancels previously scheduled IDs
        final disabledSettings = enabledSettings.copyWith(
          dailyReminderEnabled: false,
          recurringReminderEnabled: false,
          backupReminderEnabled: false,
        );
        await notificationService.syncSchedules(
          settings: disabledSettings,
          recurringRules: rules,
          nowLocal: DateTime(2026, 7, 20, 10),
        );

        expect(adapter.scheduled, isEmpty);
        expect(
          adapter.cancelledIds,
          containsAll([
            LocalNotificationService.dailyReminderId,
            LocalNotificationService.backupReminderId,
          ]),
        );
      },
    );

    testWidgets(
      'navigates to target route when a local notification is tapped',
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

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: const MyExpenseBookApp(),
          ),
        );
        await tester.pumpAndSettle();

        notificationService.handleNotificationTap('/reports');
        await tester.pumpAndSettle();

        expect(find.text('Reports'), findsWidgets);
      },
    );
  });
}
