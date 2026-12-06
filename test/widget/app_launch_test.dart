import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';

import '../helpers/fake_repositories.dart';

void main() {
  testWidgets('Root application widget renders cleanly without errors', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(InMemoryStorageService()),
          financeBookRepositoryProvider.overrideWithValue(
            InMemoryFinanceBookRepository(),
          ),
          ledgerRepositoryProvider.overrideWithValue(
            InMemoryLedgerRepository(),
          ),
          accountRepositoryProvider.overrideWithValue(
            InMemoryAccountRepository(),
          ),
          transactionRepositoryProvider.overrideWithValue(
            InMemoryTransactionRepository(),
          ),
          budgetRepositoryProvider.overrideWithValue(
            InMemoryBudgetRepository(),
          ),
          contactRepositoryProvider.overrideWithValue(
            InMemoryContactRepository(),
          ),
          recurringRuleRepositoryProvider.overrideWithValue(
            InMemoryRecurringRuleRepository(),
          ),
          accountingEntryRepositoryProvider.overrideWithValue(
            InMemoryAccountingEntryRepository(),
          ),
          appSettingsRepositoryProvider.overrideWithValue(
            InMemoryAppSettingsRepository(),
          ),
        ],
        child: const MyExpenseBookApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(MyExpenseBookApp), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
