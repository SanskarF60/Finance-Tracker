import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final thisMonthDay = DateTime.utc(now.year, now.month, 10);
  final lastMonthDay = DateTime.utc(now.year, now.month - 1, 15);

  group('Part 19 — Income & Expense and Ledger Summary Calculators', () {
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

    late Account cash;
    late Account bank;
    late Account card;
    late Account loan;
    late Ledger parentExp;
    late Ledger childExp;
    late Ledger salaryInc;
    late Transaction childTx;
    late Transaction lastMonthTx;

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
        name: 'Mixed Book',
        type: BookType.business,
        currencyCode: 'INR',
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      await books.save(book);

      // Mixed account types with substantial opening balances (must NOT count as income)
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 50000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      bank = Account(
        id: uuid.v4(),
        name: 'Bank',
        type: AccountType.bank,
        openingBalanceMinor: 200000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      card = Account(
        id: uuid.v4(),
        name: 'Credit Card',
        type: AccountType.card,
        openingBalanceMinor: 10000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      loan = Account(
        id: uuid.v4(),
        name: 'Business Loan',
        type: AccountType.loan,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      for (final a in [cash, bank, card, loan]) {
        await accounts.save(a);
      }

      parentExp = Ledger(
        id: uuid.v4(),
        name: 'Site A',
        type: LedgerType.expense,
        icon: 'work',
        color: 0xFFE53935,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      childExp = Ledger(
        id: uuid.v4(),
        name: 'Flooring',
        type: LedgerType.expense,
        parentId: parentExp.id,
        icon: 'layers',
        color: 0xFFFB8C00,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      salaryInc = Ledger(
        id: uuid.v4(),
        name: 'Consulting',
        type: LedgerType.income,
        icon: 'attach_money',
        color: 0xFF43A047,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      for (final l in [parentExp, childExp, salaryInc]) {
        await ledgers.save(l);
      }

      // Direct expense on parent (3000) + child (7000) + income (25000) + transfer (9999)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 3000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: parentExp.id,
          transactionDate: thisMonthDay,
          note: 'Site A permits',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      childTx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 7000,
        currencyCode: 'INR',
        accountId: card.id,
        ledgerId: childExp.id,
        transactionDate: thisMonthDay,
        note: 'Flooring tiles',
        createdAt: thisMonthDay,
        updatedAt: thisMonthDay,
      );
      await transactions.save(childTx);
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 25000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: salaryInc.id,
          transactionDate: thisMonthDay,
          note: 'Client invoice',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 9999,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: cash.id,
          transactionDate: thisMonthDay,
          note: 'ATM withdrawal',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );

      // Last month expense (12000)
      lastMonthTx = Transaction(
        id: uuid.v4(),
        type: TransactionType.expense,
        amountMinor: 12000,
        currencyCode: 'INR',
        accountId: bank.id,
        ledgerId: parentExp.id,
        transactionDate: lastMonthDay,
        note: 'Last month prep',
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      await transactions.save(lastMonthTx);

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

    ReportCalculationInput inputFor(
      FinanceState state,
      Map<String, int> balances,
      ReportDateRange range,
    ) {
      return ReportCalculationInput(
        accounts: state.accounts,
        ledgers: state.ledgers,
        ledgerTree: state.ledgerTree,
        transactions: state.transactions,
        transactionIndex: state.transactionIndex,
        budgets: state.budgets,
        contacts: state.contacts,
        dateRange: range,
        accountBalances: balances,
      );
    }

    test(
      'excludes opening balances & transfers, handles all date filters, nested rollups, and deleted transactions',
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

        var state = await container.read(financeStateProvider.future);
        var balances = container.read(accountBalancesProvider);

        // 1. This Month: income 25000, expense 10000 (3000 + 7000), net 15000
        final thisMonthIe = const IncomeExpenseReportCalculator().calculate(
          inputFor(state, balances, ReportDateRange.thisMonth(now)),
        );
        expect(thisMonthIe.incomeMinor, 25000);
        expect(thisMonthIe.expenseMinor, 10000);
        expect(thisMonthIe.netMinor, 15000);
        expect(thisMonthIe.transactionCount, 3); // transfer excluded!

        // 2. Last Month: income 0, expense 12000
        final lastMonthIe = const IncomeExpenseReportCalculator().calculate(
          inputFor(state, balances, ReportDateRange.lastMonth(now)),
        );
        expect(lastMonthIe.incomeMinor, 0);
        expect(lastMonthIe.expenseMinor, 12000);

        // 3. Last 3 Months & This Year: expense = 22000 (10000 + 12000)
        final last3MoIe = const IncomeExpenseReportCalculator().calculate(
          inputFor(state, balances, ReportDateRange.last3Months(now)),
        );
        expect(last3MoIe.expenseMinor, 22000);

        final customFuture = const IncomeExpenseReportCalculator().calculate(
          inputFor(
            state,
            balances,
            ReportDateRange.custom(
              DateTime(now.year + 2, 1, 1),
              DateTime(now.year + 2, 1, 31),
            ),
          ),
        );
        expect(customFuture.isEmpty, isTrue);

        // 4. Ledger Summary direct vs rolled-up totals
        final ledgerSummary = const LedgerSummaryReportCalculator().calculate(
          inputFor(state, balances, ReportDateRange.thisMonth(now)),
        );
        expect(ledgerSummary.totalIncomeMinor, 25000);
        expect(ledgerSummary.totalExpenseMinor, 10000);
        final siteANode = ledgerSummary.expenseRoots.firstWhere(
          (n) => n.ledger.id == parentExp.id,
        );
        expect(siteANode.directTotalMinor, 3000);
        expect(siteANode.rolledUpTotalMinor, 10000);
        expect(siteANode.children.single.directTotalMinor, 7000);

        // 5. Deleting a transaction updates totals immediately
        await container
            .read(financeStateProvider.notifier)
            .deleteTransaction(childTx.id);
        state = await container.read(financeStateProvider.future);
        balances = container.read(accountBalancesProvider);

        final afterDelete = const IncomeExpenseReportCalculator().calculate(
          inputFor(state, balances, ReportDateRange.thisMonth(now)),
        );
        expect(afterDelete.expenseMinor, 3000);
        expect(afterDelete.netMinor, 22000);
      },
    );

    testWidgets(
      'Income & Expenses drills down to transaction and Ledger Summary expands sub-ledgers',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final router = GoRouter(
          initialLocation: '/reports/income-expenses',
          routes: [
            GoRoute(
              path: '/reports/:slug',
              builder: (context, state) =>
                  ReportDetailScreen(reportSlug: state.pathParameters['slug']!),
            ),
            GoRoute(
              path: '/activity/:id',
              builder: (context, state) => TransactionDetailScreen(
                transactionId: state.pathParameters['id']!,
              ),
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

        expect(find.text('Total Income'), findsOneWidget);
        expect(find.text('Total Expenses'), findsOneWidget);
        expect(find.text('Expense Category Breakdown'), findsOneWidget);
        expect(find.text('Flooring'), findsOneWidget);

        // Drill down from Flooring category -> Flooring tiles transaction -> Detail screen
        await tester.tap(find.text('Flooring'));
        await tester.pumpAndSettle();
        expect(find.text('Flooring tiles'), findsOneWidget);

        await tester.tap(find.text('Flooring tiles'));
        await tester.pumpAndSettle();
        expect(find.text('Transaction Details'), findsOneWidget);

        // Open Ledger Summary and test Main Ledgers expansion + Sub-Ledgers view
        router.go('/reports/ledger-summary');
        await tester.pumpAndSettle();

        expect(find.text('Main Ledgers'), findsOneWidget);
        expect(find.text('Site A'), findsOneWidget);

        // Expand Site A to see Flooring
        await tester.tap(find.text('Site A'));
        await tester.pumpAndSettle();
        expect(find.text('Flooring'), findsOneWidget);

        // Switch to Sub-Ledgers view
        await tester.tap(find.text('Sub-Ledgers'));
        await tester.pumpAndSettle();
        expect(find.text('Flooring'), findsOneWidget);
      },
    );
  });
}
