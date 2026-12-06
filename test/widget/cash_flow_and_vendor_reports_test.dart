import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/transaction_detail_screen.dart';
import 'package:my_expense_book/features/reports/presentation/report_detail_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.now().toUtc();
  final lastMonthDay = DateTime.utc(now.year, now.month - 1, 15);
  final thisMonthDay = DateTime.utc(now.year, now.month, 10);

  group('Part 22 — Cash Flow & Vendor Report Calculators', () {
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
    late Contact vendorOrdinary;
    late Contact vendorWithReceivable;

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
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      await books.save(book);

      bank = Account(
        id: uuid.v4(),
        name: 'HDFC Bank',
        type: AccountType.bank,
        openingBalanceMinor: 100000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      cash = Account(
        id: uuid.v4(),
        name: 'Cash',
        type: AccountType.cash,
        openingBalanceMinor: 20000,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      card = Account(
        id: uuid.v4(),
        name: 'Credit Card',
        type: AccountType.card,
        openingBalanceMinor: 0,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      loan = Account(
        id: uuid.v4(),
        name: 'Term Loan',
        type: AccountType.loan,
        openingBalanceMinor: 0,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      equipment = Account(
        id: uuid.v4(),
        name: 'Equipment',
        type: AccountType.other,
        openingBalanceMinor: 0,
        currencyCode: 'INR',
        openingDate: lastMonthDay,
      );
      for (final a in [bank, cash, card, loan, equipment]) {
        await accounts.save(a);
      }

      incomeLedger = Ledger(
        id: uuid.v4(),
        name: 'Sales',
        type: LedgerType.income,
        icon: 'attach_money',
        color: 0xFF43A047,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      expenseLedger = Ledger(
        id: uuid.v4(),
        name: 'Materials',
        type: LedgerType.expense,
        icon: 'build',
        color: 0xFFE53935,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      await ledgers.save(incomeLedger);
      await ledgers.save(expenseLedger);

      vendorOrdinary = Contact(
        id: uuid.v4(),
        name: 'Cash Hardware',
        type: ContactType.vendor,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      vendorWithReceivable = Contact(
        id: uuid.v4(),
        name: 'Apex Client',
        type: ContactType.customer,
        createdAt: lastMonthDay,
        updatedAt: lastMonthDay,
      );
      await contacts.save(vendorOrdinary);
      await contacts.save(vendorWithReceivable);

      // Prior-month cash income (+30000) -> Opening Cash this month = 120000 + 30000 = 150000
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 30000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: incomeLedger.id,
          transactionDate: lastMonthDay,
          note: 'Prior month sale',
          createdAt: lastMonthDay,
          updatedAt: lastMonthDay,
        ),
      );

      // This month:
      // 1. Operating cash inflow (+50000)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 50000,
          currencyCode: 'INR',
          accountId: bank.id,
          ledgerId: incomeLedger.id,
          contactId: vendorWithReceivable.id,
          transactionDate: thisMonthDay,
          note: 'Client receipt',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 2. Operating cash outflow (-10000) to Cash Hardware
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 10000,
          currencyCode: 'INR',
          accountId: cash.id,
          ledgerId: expenseLedger.id,
          contactId: vendorOrdinary.id,
          transactionDate: thisMonthDay,
          note: 'Paid Cash Hardware',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 3. Internal transfer Bank -> Cash (15000) -> MUST be excluded from consolidated cash flow
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 15000,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: cash.id,
          transactionDate: thisMonthDay,
          note: 'Internal cash withdrawal',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 4. Credit card purchase (8000) -> non-cash, MUST be excluded from cash flow!
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 8000,
          currencyCode: 'INR',
          accountId: card.id,
          ledgerId: expenseLedger.id,
          transactionDate: thisMonthDay,
          note: 'Card purchase',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 5. Loan received into Bank (+40000 financing inflow)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 40000,
          currencyCode: 'INR',
          accountId: loan.id,
          destinationAccountId: bank.id,
          transactionDate: thisMonthDay,
          note: 'Loan disbursement',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 6. Loan repayment from Bank (-12000 financing outflow)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 12000,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: loan.id,
          transactionDate: thisMonthDay,
          note: 'Loan EMI',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );
      // 7. Asset acquisition from Bank (-25000 investing outflow)
      await transactions.save(
        Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 25000,
          currencyCode: 'INR',
          accountId: bank.id,
          destinationAccountId: equipment.id,
          transactionDate: thisMonthDay,
          note: 'Machinery purchase',
          createdAt: thisMonthDay,
          updatedAt: thisMonthDay,
        ),
      );

      // Explicit receivable for Apex Client: opening 5000 (last month) + 7000 (this month) = 12000
      // (Non-cash -> must NOT affect Cash Flow!)
      for (final e in AccountingEngine.buildOperationEntries(
        operationId: uuid.v4(),
        operationType: AccountingOperationType.receivableRecorded,
        primaryAccountId: bank.id,
        contactId: vendorWithReceivable.id,
        amountMinor: 5000,
        currencyCode: 'INR',
        entryDate: lastMonthDay,
      )) {
        await entries.save(e);
      }
      for (final e in AccountingEngine.buildOperationEntries(
        operationId: uuid.v4(),
        operationType: AccountingOperationType.receivableRecorded,
        primaryAccountId: bank.id,
        contactId: vendorWithReceivable.id,
        amountMinor: 7000,
        currencyCode: 'INR',
        entryDate: thisMonthDay,
      )) {
        await entries.save(e);
      }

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
      'reconciles opening/closing cash balances, excludes internal transfers & non-cash items, and computes vendor outstandings',
      () async {
        final container = ProviderContainer(overrides: overrides().cast());
        addTearDown(container.dispose);

        final state = await container.read(financeStateProvider.future);
        final balances = container.read(accountBalancesProvider);
        final input = ReportCalculationInput(
          accounts: state.accounts,
          ledgers: state.ledgers,
          ledgerTree: state.ledgerTree,
          transactions: state.transactions,
          transactionIndex: state.transactionIndex,
          budgets: state.budgets,
          contacts: state.contacts,
          dateRange: ReportDateRange.thisMonth(now),
          accountBalances: balances,
          accountingEntries: state.accountingEntries,
        );

        // 1. Cash Flow reconciliation
        final cf = const CashFlowReportCalculator().calculate(input);
        expect(cf.openingCashBalanceMinor, 150000);
        expect(cf.inflowsMinor, 90000); // 50000 sales + 40000 loan
        expect(
          cf.outflowsMinor,
          47000,
        ); // 10000 expense + 12000 loan EMI + 25000 asset
        expect(cf.netCashMovementMinor, 43000);
        expect(cf.closingCashBalanceMinor, 193000);
        expect(cf.isReconciled, isTrue);
        expect(cf.internalTransferCount, 1);
        expect(cf.operatingNetMinor, 40000); // 50000 - 10000
        expect(cf.investingNetMinor, -25000);
        expect(cf.financingNetMinor, 28000); // 40000 - 12000
        expect(
          cf.operatingNetMinor + cf.investingNetMinor + cf.financingNetMinor,
          cf.netCashMovementMinor,
        );

        // 2. Vendor Report: ordinary expense does NOT infer debt!
        final vr = const VendorReportCalculator().calculate(input);
        final cashHw = vr.vendors.firstWhere(
          (v) => v.contact.id == vendorOrdinary.id,
        );
        expect(cashHw.paymentsMinor, 10000);
        expect(cashHw.receiptsMinor, 0);
        expect(cashHw.openingOutstandingMinor, 0);
        expect(cashHw.outstandingBalanceMinor, 0); // NOT inferred from expense!

        final apex = vr.vendors.firstWhere(
          (v) => v.contact.id == vendorWithReceivable.id,
        );
        expect(apex.receiptsMinor, 50000);
        expect(apex.openingOutstandingMinor, 5000);
        expect(apex.receivablesMinor, 7000);
        expect(apex.outstandingBalanceMinor, 12000);
      },
    );

    testWidgets(
      'renders Cash Flow reconciliation and Vendor Ledger drill-down in UI',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1200));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final router = GoRouter(
          initialLocation: '/reports/cash-flow',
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

        expect(find.text('Closing Cash & Bank Balance'), findsOneWidget);
        expect(find.text('Reconciled'), findsOneWidget);
        expect(find.text('Operating Activities'), findsOneWidget);
        expect(find.text('Investing Activities'), findsOneWidget);
        expect(find.text('Financing Activities'), findsOneWidget);
        expect(find.text('Internal Cash Transfers Excluded'), findsOneWidget);

        // Switch to Vendor Ledger and drill down into transaction
        router.go('/reports/vendor-ledger');
        await tester.pumpAndSettle();
        expect(find.text('Cash Hardware'), findsOneWidget);
        expect(find.text('Apex Client'), findsOneWidget);

        await tester.tap(find.text('Cash Hardware'));
        await tester.pumpAndSettle();
        expect(find.text('Paid Cash Hardware'), findsOneWidget);

        await tester.tap(find.text('Paid Cash Hardware'));
        await tester.pumpAndSettle();
        expect(find.text('Transaction Details'), findsOneWidget);
      },
    );
  });
}
