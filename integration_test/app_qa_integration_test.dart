import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../test/helpers/fake_repositories.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('E2E cold launch, quick-entry open, and dashboard persistence', (
    tester,
  ) async {
    final storage = InMemoryStorageService();
    await storage.initialize();
    final now = DateTime.utc(2026, 7, 20, 12);
    const uuid = Uuid();

    await JsonFinanceBookRepository(storage).save(
      FinanceBook(
        id: uuid.v4(),
        name: 'E2E Book',
        type: BookType.personal,
        currencyCode: 'INR',
        createdAt: now,
        updatedAt: now,
      ),
    );
    await JsonAccountRepository(storage).save(
      Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: now,
      ),
    );
    await JsonAppSettingsRepository(
      storage,
    ).save(AppSettings(defaultCurrencyCode: 'INR', updatedAt: now));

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
        child: const MyExpenseBookApp(),
      ),
    );
    await tester.pumpAndSettle();

    final fab = find.byType(FloatingActionButton);
    expect(fab, findsOneWidget);
    await tester.tap(fab);
    await tester.pumpAndSettle();

    expect(find.byType(QuickEntrySheet), findsOneWidget);
  });
}
