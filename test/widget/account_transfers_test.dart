import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/app/app.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/quick_add/presentation/transfer_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

class _FailOnSecondSaveTxRepo extends InMemoryTransactionRepository {
  int _calls = 0;
  bool failOnSecond = false;

  @override
  Future<void> save(Transaction transaction) async {
    _calls++;
    if (failOnSecond && _calls == 2) {
      throw const StorageException(
        type: StorageErrorType.diskFull,
        message: 'Simulated failure on fee write',
      );
    }
    return super.save(transaction);
  }
}

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 9, 0);

  late InMemoryStorageService storage;
  late InMemoryFinanceBookRepository books;
  late InMemoryLedgerRepository ledgers;
  late InMemoryAccountRepository accounts;
  late _FailOnSecondSaveTxRepo transactions;
  late InMemoryBudgetRepository budgets;
  late InMemoryContactRepository contacts;
  late InMemoryRecurringRuleRepository recurring;
  late InMemoryAccountingEntryRepository entries;
  late InMemoryAppSettingsRepository settings;
  late Account cash;
  late Account bank;
  late Account card;
  late Ledger bankCharges;

  setUp(() async {
    storage = InMemoryStorageService();
    books = InMemoryFinanceBookRepository();
    ledgers = InMemoryLedgerRepository();
    accounts = InMemoryAccountRepository();
    transactions = _FailOnSecondSaveTxRepo();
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
      openingBalanceMinor: 50000, // ₹500.00
      currencyCode: 'INR',
      openingDate: t0,
    );
    bank = Account(
      id: uuid.v4(),
      name: 'Bank',
      type: AccountType.bank,
      openingBalanceMinor: 10000, // ₹100.00
      currencyCode: 'INR',
      openingDate: t0,
    );
    card = Account(
      id: uuid.v4(),
      name: 'Credit Card',
      type: AccountType.card,
      openingBalanceMinor: 0,
      currencyCode: 'INR',
      openingDate: t0,
    );
    bankCharges = Ledger(
      id: uuid.v4(),
      name: 'Bank Charges',
      type: LedgerType.expense,
      icon: 'account_balance',
      color: 0xFFDC2626,
      createdAt: t0,
      updatedAt: t0,
    );

    await books.save(book);
    await accounts.save(cash);
    await accounts.save(bank);
    await accounts.save(card);
    await ledgers.save(bankCharges);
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
    'normal transfer and transfer with fee update both balances without counting transfer as income/expense',
    (tester) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      // Open QuickEntrySheet -> tap Account Transfer
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Account Transfer'));
      await tester.pumpAndSettle();

      expect(find.byType(TransferScreen), findsOneWidget);

      // Invalid zero amount rejected
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Amount'),
        '0',
      );
      await tester.tap(find.text('Save Transfer'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter a valid amount greater than zero.'),
        findsOneWidget,
      );

      // Transfer 200.00 from Cash to Bank with 10.00 fee
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Amount'),
        '200.00',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Fee (optional)'),
        '10.00',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Save Transfer'));
      await tester.tap(find.text('Save Transfer'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      final balances = container.read(accountBalancesProvider);

      // Cash: 500.00 - 200.00 - 10.00 = 290.00
      expect(balances[cash.id], 29000);
      // Bank: 100.00 + 200.00 = 300.00
      expect(balances[bank.id], 30000);
      // Transfer is NOT income or expense; only the 10.00 fee is an expense
      expect(container.read(totalIncomeProvider), 0);
      expect(container.read(totalExpenseProvider), 1000);

      // Delete the transfer -> Cash & Bank revert cleanly
      final transferTx = (await transactions.getAll()).firstWhere(
        (t) => t.type == TransactionType.transfer,
      );
      await container
          .read(financeStateProvider.notifier)
          .deleteTransaction(transferTx.id);
      await tester.pumpAndSettle();

      final updatedBalances = container.read(accountBalancesProvider);
      expect(updatedBalances[cash.id], 49000); // 500 - 10 fee
      expect(updatedBalances[bank.id], 10000);
    },
  );

  testWidgets(
    'prevents self-transfer and warns on insufficient balance for asset account',
    (tester) async {
      await tester.pumpWidget(buildApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Account Transfer'));
      await tester.pumpAndSettle();

      // Change To Account to Cash (same as From Account) -> self-transfer error
      await tester.tap(find.byIcon(Icons.swap_horiz_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cash').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Amount'),
        '100.00',
      );
      await tester.ensureVisible(find.text('Save Transfer'));
      await tester.tap(find.text('Save Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Self-transfers are not allowed.'), findsOneWidget);

      // Change To Account back to Bank, enter 600.00 (> 500.00 Cash balance)
      await tester.tap(find.byIcon(Icons.swap_horiz_rounded));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bank').last);
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Transfer Amount'),
        '600.00',
      );
      await tester.pumpAndSettle();
      expect(
        find.text('Insufficient balance: Cash will become negative.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Save Transfer'));
      await tester.tap(find.text('Save Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('Insufficient Balance'), findsOneWidget);

      await tester.tap(find.text('Proceed'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
      );
      expect(container.read(accountBalancesProvider)[cash.id], -10000);
      expect(container.read(accountBalancesProvider)[bank.id], 70000);
    },
  );

  test(
    'interrupted storage operation rolls back transfer+fee atomically',
    () async {
      final container = ProviderContainer(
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
      );
      addTearDown(container.dispose);

      await container.read(financeStateProvider.future);
      transactions.failOnSecond = true;

      final transferId = uuid.v4();
      final transfer = Transaction(
        id: transferId,
        type: TransactionType.transfer,
        amountMinor: 10000,
        currencyCode: 'INR',
        accountId: cash.id,
        destinationAccountId: bank.id,
        transactionDate: t0,
        createdAt: t0,
        updatedAt: t0,
      );
      final fee = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 500,
        currencyCode: 'INR',
        ledgerId: bankCharges.id,
        accountId: cash.id,
        transactionDate: t0,
        referenceNumber: 'FEE:$transferId',
        createdAt: t0,
        updatedAt: t0,
      );

      await expectLater(
        container
            .read(financeStateProvider.notifier)
            .saveTransferWithFee(transfer: transfer, feeExpense: fee),
        throwsA(isA<StorageException>()),
      );

      // Transfer must have been rolled back so no partial state remains
      expect(await transactions.getAll(), isEmpty);
    },
  );
}
