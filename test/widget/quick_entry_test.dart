import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/core/widgets/app_buttons.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/quick_add/presentation/numeric_keypad.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _ControlledTransactionRepository extends InMemoryTransactionRepository {
  Completer<void>? pendingSave;
  bool shouldThrowOnSave = false;
  int saveCalls = 0;

  @override
  Future<void> save(Transaction transaction) async {
    saveCalls++;
    if (pendingSave != null) {
      await pendingSave!.future;
    }
    if (shouldThrowOnSave) {
      throw const StorageException(
        type: StorageErrorType.diskFull,
        message: 'Simulated disk full',
      );
    }
    return super.save(transaction);
  }
}

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 9, 0);

  group('AmountInputBuffer', () {
    test('handles digits, single decimal, max 2 decimals, and backspace', () {
      var val = '0';
      val = AmountInputBuffer.appendDigit(val, '1');
      val = AmountInputBuffer.appendDigit(val, '2');
      val = AmountInputBuffer.appendDecimal(val);
      val = AmountInputBuffer.appendDecimal(val); // ignored
      val = AmountInputBuffer.appendDigit(val, '5');
      val = AmountInputBuffer.appendDigit(val, '0');
      val = AmountInputBuffer.appendDigit(val, '9'); // ignored (max 2 decimals)
      expect(val, '12.50');
      expect(AmountInputBuffer.toMinorUnits(val), 1250);

      val = AmountInputBuffer.backspace(val);
      expect(val, '12.5');
      expect(AmountInputBuffer.backspace('5'), '0');
    });
  });

  group('QuickEntrySheet Flows', () {
    late InMemoryStorageService storage;
    late InMemoryFinanceBookRepository books;
    late InMemoryLedgerRepository ledgers;
    late InMemoryAccountRepository accounts;
    late _ControlledTransactionRepository transactions;
    late InMemoryBudgetRepository budgets;
    late InMemoryContactRepository contacts;
    late InMemoryRecurringRuleRepository recurring;
    late InMemoryAccountingEntryRepository entries;
    late InMemoryAppSettingsRepository settings;
    late Account cash;
    late Ledger food;
    late Ledger salary;

    setUp(() async {
      storage = InMemoryStorageService();
      books = InMemoryFinanceBookRepository();
      ledgers = InMemoryLedgerRepository();
      accounts = InMemoryAccountRepository();
      transactions = _ControlledTransactionRepository();
      budgets = InMemoryBudgetRepository();
      contacts = InMemoryContactRepository();
      recurring = InMemoryRecurringRuleRepository();
      entries = InMemoryAccountingEntryRepository();
      settings = InMemoryAppSettingsRepository();

      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Personal Book',
        type: BookType.personal,
        currencyCode: 'INR',
        createdAt: t0,
        updatedAt: t0,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 100000, // ₹1,000.00
        currencyCode: 'INR',
        openingDate: t0,
      );
      food = Ledger(
        id: uuid.v4(),
        name: 'Food',
        type: LedgerType.expense,
        icon: 'restaurant',
        color: 0xFFDC2626,
        createdAt: t0,
        updatedAt: t0,
      );
      salary = Ledger(
        id: uuid.v4(),
        name: 'Salary',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF15803D,
        createdAt: t0,
        updatedAt: t0,
      );

      await books.save(book);
      await accounts.save(cash);
      await ledgers.save(food);
      await ledgers.save(salary);
      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: t0,
        ),
      );
    });

    Widget buildApp() {
      return ProviderScope(
        overrides: [
          storageServiceProvider.overrideWithValue(storage),
          financeBookRepositoryProvider.overrideWithValue(books),
          ledgerRepositoryProvider.overrideWithValue(ledgers),
          accountRepositoryProvider.overrideWithValue(accounts),
          transactionRepositoryProvider.overrideWithValue(transactions),
          budgetRepositoryProvider.overrideWithValue(budgets),
          contactRepositoryProvider.overrideWithValue(contacts),
          recurringRuleRepositoryProvider.overrideWithValue(recurring),
          accountingEntryRepositoryProvider.overrideWithValue(entries),
          appSettingsRepositoryProvider.overrideWithValue(settings),
        ],
        child: const MyExpenseBookApp(),
      );
    }

    testWidgets(
      'rejects zero amount, logs decimal expense, updates balance, and supports Save & Add',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tap'));
        await tester.pumpAndSettle();
        expect(find.byType(QuickEntrySheet), findsOneWidget);

        // Zero amount rejected
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
        expect(
          find.text('Enter a valid amount greater than zero.'),
          findsOneWidget,
        );

        // Enter 125.50 via numeric keypad
        for (final key in ['1', '2', '5', '.', '5', '0']) {
          await tester.tap(find.text(key));
        }
        await tester.pumpAndSettle();
        expect(find.text('₹125.50'), findsOneWidget);

        // Select Food ledger and Save & Add
        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save & Add'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickEntrySheet), findsOneWidget);
        expect(find.text('Saved!'), findsOneWidget);

        // Switch to Income, enter 500, select Salary, and Save
        await tester.tap(find.text('Income'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('5'));
        await tester.tap(find.text('0'));
        await tester.tap(find.text('0'));
        await tester.tap(find.text('Salary'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.text('Transaction saved'), findsOneWidget);

        final allTx = await transactions.getAll();
        expect(allTx.length, 2);

        // Balance: 1000.00 - 125.50 + 500.00 = 1374.50
        await tester.tap(find.text('History'));
        await tester.pumpAndSettle();
        expect(find.text('-₹125.50'), findsOneWidget);
        expect(find.text('+₹500.00'), findsOneWidget);
      },
    );

    testWidgets('prevents double submission on rapid repeated taps', (
      tester,
    ) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Tap'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('5'));
      await tester.tap(find.text('0'));
      await tester.tap(find.text('Food'));
      await tester.pumpAndSettle();

      transactions.pendingSave = Completer<void>();

      final saveButton = find.descendant(
        of: find.byType(QuickEntrySheet),
        matching: find.byType(AppPrimaryButton),
      );
      await tester.tap(saveButton);
      await tester.pump();
      await tester.tap(saveButton, warnIfMissed: false);
      await tester.pump();

      transactions.pendingSave!.complete();
      await tester.pumpAndSettle();

      expect(transactions.saveCalls, 1);
      expect((await transactions.getAll()).length, 1);
    });

    testWidgets(
      'storage failure keeps sheet open, shows error, and preserves input',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tap'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('4'));
        await tester.tap(find.text('2'));
        await tester.tap(find.text('Food'));
        await tester.pumpAndSettle();

        transactions.shouldThrowOnSave = true;
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();

        expect(find.byType(QuickEntrySheet), findsOneWidget);
        expect(
          find.textContaining('Failed to save transaction'),
          findsOneWidget,
        );
        expect(find.text('₹42.00'), findsOneWidget);
      },
    );

    testWidgets(
      'unsaved changes confirmation and draft preservation across dismiss/reopen',
      (tester) async {
        await tester.pumpWidget(buildApp());
        await tester.pumpAndSettle();

        await tester.tap(find.text('Tap'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('7'));
        await tester.tap(find.text('5'));
        await tester.pumpAndSettle();

        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        expect(find.text('Unsaved Transaction'), findsOneWidget);

        await tester.tap(find.text('Save Draft'));
        await tester.pumpAndSettle();
        expect(find.byType(QuickEntrySheet), findsNothing);

        // Reopen -> draft ₹75.00 is restored
        await tester.tap(find.text('Tap'));
        await tester.pumpAndSettle();
        expect(find.text('₹75.00'), findsOneWidget);
      },
    );
  });
}
