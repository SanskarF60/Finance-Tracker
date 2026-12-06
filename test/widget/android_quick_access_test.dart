import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/ios_quick_access_service.dart';
import 'package:my_expense_book/data/local/local_notification_service.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FakeAndroidQuickAccessAdapter implements QuickAccessPlatformAdapter {
  final List<Map<String, dynamic>> publishedSnapshots = [];
  String? initialDeepLink;
  final StreamController<String> _deepLinkController =
      StreamController<String>.broadcast();

  void emitDeepLink(String url) => _deepLinkController.add(url);

  @override
  Future<void> writeWidgetSnapshot(Map<String, dynamic> snapshotJson) async {
    publishedSnapshots.add(snapshotJson);
  }

  @override
  Future<List<Map<String, dynamic>>> readPendingOperations() async => const [];

  @override
  Future<void> acknowledgeOperation(String operationId) async {}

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

  group('Part 28 — Android Quick Access, Widgets, Shortcuts & Tile', () {
    late InMemoryStorageService storage;
    late _FakeAndroidQuickAccessAdapter adapter;
    late IosQuickAccessService quickAccessService;
    late SecurityService security;
    late LocalNotificationService notificationService;

    setUp(() async {
      storage = InMemoryStorageService();
      await storage.initialize();
      adapter = _FakeAndroidQuickAccessAdapter();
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

    testWidgets(
      'handles cold launch deep link, warm repeated intents, and widget snapshot refresh',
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

        // Cold launch with expense shortcut deep link
        adapter.initialDeepLink = 'myexpensebook://quick-add?type=expense';

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: const MyExpenseBookApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(adapter.publishedSnapshots, isNotEmpty);
        var sheet = tester.widget<QuickEntrySheet>(
          find.byType(QuickEntrySheet),
        );
        expect(sheet.initialType, TransactionType.expense);

        // Repeated warm intents switch cleanly without duplicating records
        adapter.emitDeepLink('myexpensebook://quick-add?type=income');
        await tester.pumpAndSettle();
        sheet = tester.widget<QuickEntrySheet>(find.byType(QuickEntrySheet));
        expect(sheet.initialType, TransactionType.income);

        adapter.emitDeepLink('myexpensebook://quick-add?type=income');
        await tester.pumpAndSettle();
        expect(find.byType(QuickEntrySheet), findsOneWidget);
        expect((await JsonTransactionRepository(storage).getAll()), isEmpty);
      },
    );

    testWidgets(
      'cold launch after process termination enforces AppLockGate when locked',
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

        adapter.initialDeepLink = 'myexpensebook://quick-add?type=expense';

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: const MyExpenseBookApp(),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('App Locked'), findsOneWidget);
      },
    );

    test(
      'AndroidManifest declares widgets, shortcuts, and tile without SMS or accessibility permissions',
      () {
        final manifestFile = File('android/app/src/main/AndroidManifest.xml');
        expect(manifestFile.existsSync(), isTrue);
        final manifest = manifestFile.readAsStringSync();

        // Must declare widgets, shortcuts, deep links, and Quick Settings tile
        expect(manifest, contains('android:scheme="myexpensebook"'));
        expect(manifest, contains('android.app.shortcuts'));
        expect(manifest, contains('.QuickExpenseWidgetProvider'));
        expect(manifest, contains('.QuickIncomeWidgetProvider'));
        expect(manifest, contains('.BudgetSummaryWidgetProvider'));
        expect(manifest, contains('.QuickExpenseTileService'));
        expect(manifest, contains('BIND_QUICK_SETTINGS_TILE'));

        // Must NEVER request accessibility, SMS, or notification-listener access
        expect(manifest, isNot(contains('BIND_ACCESSIBILITY_SERVICE')));
        expect(manifest, isNot(contains('READ_SMS')));
        expect(manifest, isNot(contains('RECEIVE_SMS')));
        expect(manifest, isNot(contains('BIND_NOTIFICATION_LISTENER_SERVICE')));

        final shortcutsFile = File(
          'android/app/src/main/res/xml/shortcuts.xml',
        );
        expect(shortcutsFile.existsSync(), isTrue);
        final shortcuts = shortcutsFile.readAsStringSync();
        expect(shortcuts, contains('myexpensebook://quick-add?type=expense'));
        expect(shortcuts, contains('myexpensebook://quick-add?type=income'));
      },
    );
  });
}
