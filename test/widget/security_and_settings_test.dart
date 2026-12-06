import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/data/local/backup_service.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/security/presentation/app_lock_gate.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> data = {};

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

class _FakeBiometrics implements BiometricAuthAdapter {
  _FakeBiometrics({this.available = true, this.succeeds = false});

  bool available;
  bool succeeds;
  int calls = 0;

  @override
  Future<bool> authenticate({required String reason}) async {
    calls++;
    return succeeds;
  }

  @override
  Future<bool> isAvailable() async => available;
}

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 7, 20, 12);

  group('Part 25 — SecurityService & PIN Hashing', () {
    test(
      'stores salted PIN hash in secure storage (never plaintext) and checks lock timeout',
      () async {
        final store = _InMemorySecureStore();
        final security = SecurityService(store: store);

        expect(await security.hasPin(), isFalse);
        await security.setPin('4829');
        expect(await security.hasPin(), isTrue);

        // Plaintext PIN is never stored
        expect(store.data.values.any((v) => v.contains('4829')), isFalse);

        expect(await security.verifyPin('4829'), isTrue);
        expect(await security.verifyPin('0000'), isFalse);

        // Background timeout policy
        final bg = DateTime(2026, 7, 20, 12, 0, 0);
        expect(
          SecurityService.shouldLockOnResume(
            appLockEnabled: true,
            backgroundedAt: bg,
            timeoutSeconds: 30,
            now: bg.add(const Duration(seconds: 10)),
          ),
          isFalse,
        );
        expect(
          SecurityService.shouldLockOnResume(
            appLockEnabled: true,
            backgroundedAt: bg,
            timeoutSeconds: 30,
            now: bg.add(const Duration(seconds: 31)),
          ),
          isTrue,
        );

        await security.clearPin();
        expect(await security.hasPin(), isFalse);
      },
    );
  });

  group('Part 25 — AppLockGate, SettingsScreen & Delete All Data', () {
    late InMemoryStorageService storage;
    late _InMemorySecureStore secureStore;
    late _FakeBiometrics biometrics;
    late SecurityService security;

    setUp(() async {
      storage = InMemoryStorageService();
      await storage.initialize();
      secureStore = _InMemorySecureStore();
      biometrics = _FakeBiometrics(available: true, succeeds: false);
      security = SecurityService(store: secureStore, biometrics: biometrics);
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
      securityServiceProvider.overrideWithValue(security),
    ];

    testWidgets(
      'handles app-switcher privacy shield, biometric cancellation, PIN fallback, and background locking',
      (tester) async {
        await security.setPin('1234');
        await JsonAppSettingsRepository(storage).save(
          AppSettings(
            defaultCurrencyCode: 'INR',
            appLockEnabled: true,
            biometricLockEnabled: true,
            lockTimeoutSeconds: 0,
            hideAmountsInAppSwitcher: true,
            updatedAt: now,
          ),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const AppLockGate(
                child: Scaffold(body: Center(child: Text('Unlocked Content'))),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Locked on launch; biometric failed/cancelled -> PIN fallback visible
        expect(biometrics.calls, 1);
        expect(find.text('App Locked'), findsOneWidget);

        // Wrong PIN rejected
        await tester.enterText(find.byType(TextField), '9999');
        await tester.tap(find.text('Unlock'));
        await tester.pumpAndSettle();
        expect(find.text('Incorrect PIN. Please try again.'), findsOneWidget);

        // Correct PIN unlocks
        await tester.enterText(find.byType(TextField), '1234');
        await tester.tap(find.text('Unlock'));
        await tester.pumpAndSettle();
        expect(find.text('Unlocked Content'), findsOneWidget);

        // Backgrounding shows privacy shield in app switcher
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        await tester.pump();
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        await tester.pump();
        expect(find.text('Sensitive financial values hidden'), findsOneWidget);

        // Resuming locks again with timeout 0
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.text('App Locked'), findsOneWidget);
      },
    );

    testWidgets(
      'renders all 9 settings sections, restricts currency change with records, and deletes all data including recovery copies',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final book = FinanceBook(
          id: uuid.v4(),
          name: 'Personal',
          type: BookType.personal,
          currencyCode: 'INR',
          createdAt: now,
          updatedAt: now,
        );
        await JsonFinanceBookRepository(storage).save(book);
        await JsonAccountRepository(storage).save(
          Account(
            id: uuid.v4(),
            name: 'Cash',
            type: AccountType.cash,
            openingBalanceMinor: 10000,
            currencyCode: 'INR',
            openingDate: now,
          ),
        );
        await JsonAppSettingsRepository(storage).save(
          AppSettings(
            activeBookId: book.id,
            defaultCurrencyCode: 'INR',
            updatedAt: now,
          ),
        );
        await security.setPin('5678');

        // Create an internal backup recovery copy
        await BackupService(storage).createLocalBackup(label: 'Internal copy');
        expect((await BackupService(storage).listLocalBackups()).length, 1);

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

        // Verify all 9 sections (scrolling down for lower sections in lazy ListView)
        expect(find.text('Appearance'), findsOneWidget);
        expect(find.text('Currency & Financial Periods'), findsOneWidget);
        expect(find.text('Default Account'), findsOneWidget);
        expect(find.text('Default Transaction Preferences'), findsOneWidget);
        expect(find.text('Security'), findsOneWidget);

        await tester.scrollUntilVisible(
          find.text('Notifications'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Notifications'), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Export'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('Backup & Restore'), findsWidgets);
        expect(find.text('Export'), findsOneWidget);
        expect(find.text('About & Privacy'), findsOneWidget);
        expect(find.text('Delete All Data'), findsOneWidget);

        // Scroll back up to test currency lock
        await tester.scrollUntilVisible(
          find.text('Default Currency'),
          -200,
          scrollable: find.byType(Scrollable).first,
        );

        // Currency change restricted when records exist
        await tester.tap(find.text('Default Currency'));
        await tester.pumpAndSettle();
        expect(find.text('Currency Locked'), findsOneWidget);
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();

        // Scroll to Delete All Data and confirm
        await tester.drag(find.byType(ListView), const Offset(0, -1000));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete All Data'));
        await tester.pumpAndSettle();

        expect(
          find.textContaining('Exported backup or CSV files saved outside'),
          findsOneWidget,
        );
        await tester.tap(find.text('Delete Everything'));
        await tester.pumpAndSettle();

        // Verify all records, internal backups, and PIN are deleted
        expect(await JsonAccountRepository(storage).getAll(), isEmpty);
        expect(await JsonFinanceBookRepository(storage).getAll(), isEmpty);
        expect(await BackupService(storage).listLocalBackups(), isEmpty);
        expect(await security.hasPin(), isFalse);
      },
    );
  });
}
