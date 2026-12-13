import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/data/local/security_service.dart';
import 'package:my_expense_book/data/remote/cloud_api_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/home/presentation/home_screen.dart';
import 'package:my_expense_book/features/settings/presentation/settings_screen.dart';

import '../helpers/fake_repositories.dart';

class _InMemorySecureStore implements SecureKeyValueStore {
  final Map<String, String> _data = {};

  @override
  Future<void> delete(String key) async => _data.remove(key);

  @override
  Future<String?> read(String key) async => _data[key];

  @override
  Future<void> write(String key, String value) async => _data[key] = value;
}

class _FakeBiometricAdapter implements BiometricAuthAdapter {
  _FakeBiometricAdapter({this.available = true, this.succeed = true});

  bool available;
  bool succeed;
  int authCalls = 0;

  @override
  Future<bool> authenticate({required String reason}) async {
    authCalls++;
    return succeed;
  }

  @override
  Future<bool> isAvailable() async => available;
}

void main() {
  testWidgets(
    'first-time sign up -> biometric lock setup -> persistent session -> logout -> password & biometric login -> settings management',
    (tester) async {
      final store = _InMemorySecureStore();
      final biometrics = _FakeBiometricAdapter(available: true, succeed: true);
      final security = SecurityService(
        store: store,
        biometrics: biometrics,
        enforceAccountAuth: true,
      );

      final storage = InMemoryStorageService();
      final bookRepo = InMemoryFinanceBookRepository();
      final ledgerRepo = InMemoryLedgerRepository();
      final accountRepo = InMemoryAccountRepository();
      final txRepo = InMemoryTransactionRepository();
      final budgetRepo = InMemoryBudgetRepository();
      final contactRepo = InMemoryContactRepository();
      final recurringRepo = InMemoryRecurringRuleRepository();
      final accountingRepo = InMemoryAccountingEntryRepository();
      final settingsRepo = InMemoryAppSettingsRepository();
      final now = DateTime.now().toUtc();
      const bookId = '11111111-1111-4111-8111-111111111111';
      await bookRepo.save(
        FinanceBook(
          id: bookId,
          name: 'Personal',
          type: BookType.personal,
          currencyCode: 'INR',
          createdAt: now,
          updatedAt: now,
        ),
      );
      await settingsRepo.save(
        AppSettings(
          activeBookId: bookId,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );

      List<dynamic> buildOverrides() => [
        storageServiceProvider.overrideWithValue(storage),
        financeBookRepositoryProvider.overrideWithValue(bookRepo),
        ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
        accountRepositoryProvider.overrideWithValue(accountRepo),
        transactionRepositoryProvider.overrideWithValue(txRepo),
        budgetRepositoryProvider.overrideWithValue(budgetRepo),
        contactRepositoryProvider.overrideWithValue(contactRepo),
        recurringRuleRepositoryProvider.overrideWithValue(recurringRepo),
        accountingEntryRepositoryProvider.overrideWithValue(accountingRepo),
        appSettingsRepositoryProvider.overrideWithValue(settingsRepo),
        securityServiceProvider.overrideWithValue(security),
      ];

      // 1. First launch: shows SignUpScreen
      await tester.pumpWidget(
        ProviderScope(
          overrides: buildOverrides().cast(),
          child: const MyExpenseBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Create Your Account'), findsOneWidget);

      // Verify "Already have an account? Sign In" switches to LoginScreen and back
      await tester.ensureVisible(find.text('Already have an account? Sign In'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Already have an account? Sign In'));
      await tester.pumpAndSettle();
      expect(find.text('Welcome Back'), findsOneWidget);
      await tester.tap(find.text('Create a Different Account'));
      await tester.pumpAndSettle();
      expect(find.text('Create Your Account'), findsOneWidget);

      // Fill Sign Up form
      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Sanskar Sakhareliya');
      await tester.enterText(fields.at(1), 'sanskar@example.com');
      await tester.enterText(fields.at(2), 'secret123');
      await tester.enterText(fields.at(3), 'secret123');
      await tester.ensureVisible(find.text('Create Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      // 2. First-time biometric lock prompt appears
      expect(
        find.text('Lock App with Fingerprint or Face Lock?'),
        findsOneWidget,
      );
      await tester.tap(find.text('Enable Fingerprint / Face Lock'));
      await tester.pumpAndSettle();

      expect(biometrics.authCalls, 1);
      expect(find.byType(HomeScreen), findsOneWidget);

      // 3. Simulated cold restart: does NOT ask to sign up again; unlocks with biometrics
      await tester.pumpWidget(
        ProviderScope(
          key: UniqueKey(),
          overrides: buildOverrides().cast(),
          child: const MyExpenseBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Create Your Account'), findsNothing);
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(biometrics.authCalls, 2);

      // 4. Open Settings -> verify Account section + Biometric toggle + Logout
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text('Sanskar Sakhareliya'), findsOneWidget);
      expect(find.text('sanskar@example.com'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Fingerprint / Face Lock'),
        200,
      );
      expect(find.text('Fingerprint / Face Lock'), findsOneWidget);

      // Log Out
      await tester.scrollUntilVisible(find.text('Log Out'), -200);
      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log Out'));
      await tester.pumpAndSettle();

      // 5. LoginScreen appears with Fingerprint / Face Lock + Password login
      expect(find.text('Welcome back, Sanskar Sakhareliya'), findsOneWidget);
      expect(find.text('Log In with Fingerprint / Face Lock'), findsOneWidget);

      // Wrong password fails
      final loginFields = find.byType(TextField);
      await tester.enterText(loginFields.at(1), 'wrongpass');
      await tester.tap(find.widgetWithText(FilledButton, 'Log In'));
      await tester.pumpAndSettle();
      expect(
        find.text('Incorrect email or password. Please try again.'),
        findsOneWidget,
      );

      // Correct password logs in
      await tester.enterText(loginFields.at(1), 'secret123');
      await tester.tap(find.widgetWithText(FilledButton, 'Log In'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);

      // Log out again and log in with Fingerprint / Face Lock
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Log Out'), -200);
      await tester.tap(find.text('Log Out'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Log Out'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Log In with Fingerprint / Face Lock'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );

  testWidgets(
    'cloud API sign up, persistent token, and Settings manual cloud upload tracking',
    (tester) async {
      final store = _InMemorySecureStore();
      final biometrics = _FakeBiometricAdapter(
        available: false,
        succeed: false,
      );
      DateTime? uploadedAt;
      Map<String, dynamic>? uploadedPayload;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/auth/signup') {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          return http.Response(
            jsonEncode({
              'token': 'jwt-token-123',
              'user': {
                'id': 'mongo-user-1',
                'name': body['name'],
                'email': body['email'],
                'primaryCurrency': body['primaryCurrency'],
                'lastCloudSyncAt': null,
                'createdAt': '2026-12-06T07:00:00.000Z',
              },
            }),
            201,
          );
        }
        if (request.url.path == '/api/sync/upload') {
          expect(request.headers['Authorization'], 'Bearer jwt-token-123');
          uploadedPayload = jsonDecode(request.body) as Map<String, dynamic>;
          uploadedAt = DateTime.utc(2026, 12, 6, 13, 30);
          return http.Response(
            jsonEncode({
              'lastCloudSyncAt': uploadedAt!.toIso8601String(),
              'summary': uploadedPayload!['summary'],
            }),
            200,
          );
        }
        if (request.url.path == '/api/sync/download') {
          expect(request.headers['Authorization'], 'Bearer jwt-token-123');
          return http.Response(
            jsonEncode({
              'lastCloudSyncAt': uploadedAt?.toIso8601String(),
              'summary': uploadedPayload?['summary'],
              'payload': uploadedPayload?['payload'],
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Not found'}), 404);
      });

      final cloudApi = CloudApiService(
        client: mockClient,
        baseUrl: 'http://localhost:4000',
      );
      final security = SecurityService(
        store: store,
        biometrics: biometrics,
        cloudApi: cloudApi,
        enforceAccountAuth: true,
      );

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
            cloudApiServiceProvider.overrideWithValue(cloudApi),
            securityServiceProvider.overrideWithValue(security),
          ],
          child: const MyExpenseBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Sanskar Cloud');
      await tester.enterText(fields.at(1), 'cloud@example.com');
      await tester.enterText(fields.at(2), 'secret123');
      await tester.enterText(fields.at(3), 'secret123');
      await tester.ensureVisible(find.text('Create Account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Continue to App'));
      await tester.pumpAndSettle();
      expect(find.byType(HomeScreen), findsOneWidget);
      expect(await security.getAuthToken(), 'jwt-token-123');

      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Cloud Backup & Sync'));
      await tester.pumpAndSettle();

      expect(find.text('Not uploaded to cloud yet'), findsOneWidget);
      await tester.tap(find.text('Upload All Data to Cloud'));
      await tester.pumpAndSettle();

      expect(uploadedAt, isNotNull);
      expect(uploadedPayload?['payload'], isA<Map<String, dynamic>>());
      expect(find.text('Not uploaded to cloud yet'), findsNothing);
      expect(find.textContaining('Uploaded up to '), findsOneWidget);

      await tester.tap(find.text('Pull Data from Cloud'));
      await tester.pumpAndSettle();
      expect(find.text('Pull Data from Cloud?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Pull & Restore'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Pulled and restored 0 transactions from cloud.'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'global DB kill switch blocks app when isAppEnabled is false and unblocks on Retry when true',
    (tester) async {
      final store = _InMemorySecureStore();
      final biometrics = _FakeBiometricAdapter(
        available: false,
        succeed: false,
      );
      var appEnabled = false;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/app-config') {
          return http.Response(
            jsonEncode({
              'isAppEnabled': appEnabled,
              'maintenanceMessage': 'App paused by admin.',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Not found'}), 404);
      });

      final cloudApi = CloudApiService(
        client: mockClient,
        baseUrl: 'http://localhost:4000',
      );
      final security = SecurityService(
        store: store,
        biometrics: biometrics,
        cloudApi: cloudApi,
        enforceAccountAuth: true,
      );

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
            cloudApiServiceProvider.overrideWithValue(cloudApi),
            securityServiceProvider.overrideWithValue(security),
          ],
          child: const MyExpenseBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Blocked when isAppEnabled == false
      expect(find.text('Application Unavailable'), findsOneWidget);
      expect(find.text('App paused by admin.'), findsOneWidget);
      expect(find.text('Create Your Account'), findsNothing);

      // Re-enable in DB and tap Retry
      appEnabled = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Application Unavailable'), findsNothing);
      expect(find.text('Create Your Account'), findsOneWidget);
    },
  );

  testWidgets(
    'global DB kill switch blocks app when isAppEnabled is false and unblocks on Retry when true',
    (tester) async {
      final store = _InMemorySecureStore();
      final biometrics = _FakeBiometricAdapter(
        available: false,
        succeed: false,
      );
      var appEnabled = false;

      final mockClient = MockClient((request) async {
        if (request.url.path == '/api/app-config') {
          return http.Response(
            jsonEncode({
              'isAppEnabled': appEnabled,
              'maintenanceMessage': 'App paused by admin.',
            }),
            200,
          );
        }
        return http.Response(jsonEncode({'error': 'Not found'}), 404);
      });

      final cloudApi = CloudApiService(
        client: mockClient,
        baseUrl: 'http://localhost:4000',
      );
      final security = SecurityService(
        store: store,
        biometrics: biometrics,
        cloudApi: cloudApi,
        enforceAccountAuth: true,
      );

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
            cloudApiServiceProvider.overrideWithValue(cloudApi),
            securityServiceProvider.overrideWithValue(security),
          ],
          child: const MyExpenseBookApp(),
        ),
      );
      await tester.pumpAndSettle();

      // Blocked when isAppEnabled == false
      expect(find.text('Application Unavailable'), findsOneWidget);
      expect(find.text('App paused by admin.'), findsOneWidget);
      expect(find.text('Create Your Account'), findsNothing);

      // Re-enable in DB and tap Retry
      appEnabled = true;
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Application Unavailable'), findsNothing);
      expect(find.text('Create Your Account'), findsOneWidget);
    },
  );
}
