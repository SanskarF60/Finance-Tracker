import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final start = DateTime.utc(now.year, now.month, 1);

  group('Part 21 — Accounting Engine & Invariants', () {
    late InMemoryStorageService storage;
    late InMemoryFinanceBookRepository books;
    late InMemoryLedgerRepository ledgers;
    late InMemoryAccountRepository accounts;
    late InMemoryTransactionRepository transactions;
    late InMemoryBudgetRepository budgets;
    late InMemoryContactRepository contacts;
    late InMemoryRecurringRuleRepository recurring;
    late InMemoryAccountingEntryRepository entries;
    late InMemoryAppSettingsRepository settings;

    late Account bank;
    late Account cash;
    late Account card;
    late Account loan;
    late Account equipment;
    late Ledger incomeLedger;
    late Ledger expenseLedger;

    setUp(() async {
      storage = InMemoryStorageService();
      books = InMemoryFinanceBookRepository();
      ledgers = InMemoryLedgerRepository();
      accounts = InMemoryAccountRepository();
      transactions = InMemoryTransactionRepository();
      budgets = InMemoryBudgetRepository();
      contacts = InMemoryContactRepository();
      recurring = InMemoryRecurringRuleRepository();
      entries = InMemoryAccountingEntryRepository();
      settings = InMemoryAppSettingsRepository();

      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Business Book',
        type: BookType.business,
        currencyCode: 'INR',
        createdAt: start,
        updatedAt: start,
      );
      await books.save(book);

      bank = Account(
        id: uuid.v4(),
        name: 'HDFC Bank',
        type: AccountType.bank,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: start,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 20000,
        currencyCode: 'INR',
        openingDate: start,
      );
      card = Account(
        id: uuid.v4(),
        name: 'Corporate Card',
        type: AccountType.card,
        openingBalanceMinor: 15000,
        currencyCode: 'INR',
        openingDate: start,
      );
      loan = Account(
        id: uuid.v4(),
        name: 'Term Loan',
        type: AccountType.loan,
        openingBalanceMinor: 0,
        currencyCode: 'INR',
        openingDate: start,
      );
      equipment = Account(
        id: uuid.v4(),
        name: 'Equipment',
        type: AccountType.other,
        openingBalanceMinor: 0,
        currencyCode: 'INR',
        openingDate: start,
      );
      for (final a in [bank, cash, card, loan, equipment]) {
        await accounts.save(a);
      }

      incomeLedger = Ledger(
        id: uuid.v4(),
        name: 'Consulting',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF43A047,
        createdAt: start,
        updatedAt: start,
      );
      expenseLedger = Ledger(
        id: uuid.v4(),
        name: 'Supplies',
        type: LedgerType.expense,
        icon: 'build',
        color: 0xFFE53935,
        createdAt: start,
        updatedAt: start,
      );
      await ledgers.save(incomeLedger);
      await ledgers.save(expenseLedger);

      // Add a large budget (must NEVER be counted as an asset!)
      await budgets.save(
        Budget(
          id: uuid.v4(),
          ledgerId: expenseLedger.id,
          amountMinor: 9999999,
          periodType: BudgetPeriodType.monthly,
          startDate: start,
          endDate: DateTime.utc(now.year, now.month + 1, 0),
        ),
      );

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          updatedAt: now,
        ),
      );
    });

    List<dynamic> overrides() => [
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
    ];

    test(
      'maintains equal debits/credits, Assets = Liabilities + Equity, idempotent migration, edit, and delete',
      () async {
        // Pre-populate legacy transactions BEFORE accounting migration runs
        final legacyIncome = Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 50000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: incomeLedger.id,
          transactionDate: now,
          note: 'Legacy consulting',
          createdAt: now,
          updatedAt: now,
        );
        final legacyExpense = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 10000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: expenseLedger.id,
          transactionDate: now,
          note: 'Legacy supplies',
          createdAt: now,
          updatedAt: now,
        );
        final legacyTransfer = Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 5000,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: cash.id,
          transactionDate: now,
          note: 'Cash top-up',
          createdAt: now,
          updatedAt: now,
        );
        await transactions.save(legacyIncome);
        await transactions.save(legacyExpense);
        await transactions.save(legacyTransfer);

        final container = ProviderContainer(overrides: overrides().cast());
        addTearDown(container.dispose);

        // First launch runs idempotent migration automatically
        var state = await container.read(financeStateProvider.future);
        final initialEntryCount = state.accountingEntries.length;
        // 3 accounts with non-zero opening balances (6 entries) + 3 txs (6 entries) = 12
        expect(initialEntryCount, 12);
        expect(
          AccountingEngine.verifyBalanced(state.accountingEntries),
          isTrue,
        );

        // Re-running syncAccountingEntries must NOT double-post
        final notifier = container.read(financeStateProvider.notifier);
        await notifier.syncAccountingEntries();
        state = await container.read(financeStateProvider.future);
        expect(state.accountingEntries.length, initialEntryCount);

        // Verify Balance Sheet:
        // Assets: Bank (100000 + 50000 - 5000 = 145000) + Cash (20000 - 10000 + 5000 = 15000) = 160000
        // Liabilities: Card (15000)
        // Equity: 160000 - 15000 = 145000
        // Budgets (9999999) are NOT included, receivables/payables NOT fabricated (0)
        var bs = AccountingEngine.computeBalanceSheet(
          accounts: state.accounts,
          transactions: state.transactions,
          accountingEntries: state.accountingEntries,
          asOfDate: now,
        );
        expect(bs.assetsMinor, 160000);
        expect(bs.liabilitiesMinor, 15000);
        expect(bs.equityMinor, 145000);
        expect(bs.receivablesMinor, 0);
        expect(bs.payablesMinor, 0);
        expect(bs.isEquationBalanced, isTrue);
        expect(bs.areEntriesBalanced, isTrue);

        // Advanced operations: Asset Acquisition, Loan Received, Loan Repayment,
        // Owner Contribution, Owner Withdrawal, Receivable, Payable
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.assetAcquisition,
          primaryAccountId: bank.id,
          secondaryAccountId: equipment.id,
          amountMinor: 30000,
          currencyCode: 'INR',
          entryDate: now,
          memo: 'Laptop purchase',
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.loanReceived,
          primaryAccountId: bank.id,
          secondaryAccountId: loan.id,
          amountMinor: 40000,
          currencyCode: 'INR',
          entryDate: now,
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.loanRepayment,
          primaryAccountId: bank.id,
          secondaryAccountId: loan.id,
          amountMinor: 10000,
          currencyCode: 'INR',
          entryDate: now,
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.ownerContribution,
          primaryAccountId: bank.id,
          amountMinor: 25000,
          currencyCode: 'INR',
          entryDate: now,
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.ownerWithdrawal,
          primaryAccountId: cash.id,
          amountMinor: 5000,
          currencyCode: 'INR',
          entryDate: now,
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.receivableRecorded,
          primaryAccountId: bank.id,
          amountMinor: 12000,
          currencyCode: 'INR',
          entryDate: now,
        );
        await notifier.postAdvancedAccountingOperation(
          operationType: AccountingOperationType.payableRecorded,
          primaryAccountId: bank.id,
          amountMinor: 7000,
          currencyCode: 'INR',
          entryDate: now,
        );

        state = await container.read(financeStateProvider.future);
        expect(
          AccountingEngine.verifyBalanced(state.accountingEntries),
          isTrue,
        );

        bs = AccountingEngine.computeBalanceSheet(
          accounts: state.accounts,
          transactions: state.transactions,
          accountingEntries: state.accountingEntries,
          asOfDate: now,
        );
        expect(bs.receivablesMinor, 12000);
        expect(bs.payablesMinor, 7000);
        expect(bs.isEquationBalanced, isTrue);
        expect(bs.areEntriesBalanced, isTrue);

        // Edit transaction -> keeps entries balanced and updates without duplicating
        await notifier.saveTransaction(
          legacyExpense.copyWith(amountMinor: 12000, updatedAt: now),
        );
        state = await container.read(financeStateProvider.future);
        expect(
          AccountingEngine.verifyBalanced(state.accountingEntries),
          isTrue,
        );

        // Delete transaction -> removes derived entries and keeps equation balanced
        await notifier.deleteTransaction(legacyIncome.id);
        state = await container.read(financeStateProvider.future);
        expect(
          state.accountingEntries.any(
            (e) => e.transactionId == legacyIncome.id,
          ),
          isFalse,
        );
        bs = AccountingEngine.computeBalanceSheet(
          accounts: state.accounts,
          transactions: state.transactions,
          accountingEntries: state.accountingEntries,
          asOfDate: now,
        );
        expect(bs.isEquationBalanced, isTrue);
        expect(bs.areEntriesBalanced, isTrue);
      },
    );

    testWidgets(
      'Balance Sheet screen displays Assets, Liabilities, Equity, As-of date, and posts advanced entry',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final router = GoRouter(
          initialLocation: '/reports/balance-sheet',
          routes: [
            GoRoute(
              path: '/reports/:slug',
              builder: (context, state) =>
                  ReportDetailScreen(reportSlug: state.pathParameters['slug']!),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: overrides().cast(),
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Equity / Net Worth'), findsOneWidget);
        expect(find.text('Balanced'), findsOneWidget);
        expect(find.text('Total Assets'), findsOneWidget);
        expect(find.text('Total Liabilities'), findsOneWidget);
        expect(find.text('HDFC Bank'), findsOneWidget);
        expect(find.text('Corporate Card'), findsOneWidget);

        // Open Advanced Accounting Entry sheet and post a Receivable
        await tester.tap(find.text('Accounting Entry'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Asset Acquisition'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Record Receivable'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.widgetWithText(TextField, 'Amount'),
          '1500',
        );
        await tester.tap(find.text('Post Balanced Entry'));
        await tester.pumpAndSettle();

        expect(find.text('Accounts Receivable'), findsOneWidget);
        expect(find.text('Balanced'), findsOneWidget);
      },
    );
  });
}
