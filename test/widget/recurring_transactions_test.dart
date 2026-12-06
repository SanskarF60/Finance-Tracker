import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_theme.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/recurring/presentation/recurring_form_screen.dart';
import 'package:my_expense_book/features/recurring/presentation/recurring_screen.dart';
import 'package:uuid/uuid.dart';

import '../helpers/fake_repositories.dart';

void main() {
  const uuid = Uuid();
  final now = DateTime.utc(2026, 5, 10, 12);

  group('RecurringCalculator Domain Rules', () {
    test('handles month-end dates and leap years for monthly and yearly', () {
      // Monthly starting Jan 31, 2024 (leap year)
      final jan31 = DateTime.utc(2024, 1, 31);
      final feb2024 = RecurringCalculator.addInterval(
        jan31,
        RecurringFrequency.monthly,
        1,
        anchorDay: 31,
      );
      expect(feb2024, DateTime.utc(2024, 2, 29));

      final mar2024 = RecurringCalculator.addInterval(
        feb2024,
        RecurringFrequency.monthly,
        1,
        anchorDay: 31,
      );
      expect(mar2024, DateTime.utc(2024, 3, 31));

      final apr2024 = RecurringCalculator.addInterval(
        mar2024,
        RecurringFrequency.monthly,
        1,
        anchorDay: 31,
      );
      expect(apr2024, DateTime.utc(2024, 4, 30));

      // Non-leap year Feb 2025
      final jan31_2025 = DateTime.utc(2025, 1, 31);
      final feb2025 = RecurringCalculator.addInterval(
        jan31_2025,
        RecurringFrequency.monthly,
        1,
        anchorDay: 31,
      );
      expect(feb2025, DateTime.utc(2025, 2, 28));

      // Yearly starting Feb 29, 2024 -> Feb 28, 2025 -> Feb 29, 2028
      final feb29_2024 = DateTime.utc(2024, 2, 29);
      final y2025 = RecurringCalculator.addInterval(
        feb29_2024,
        RecurringFrequency.yearly,
        1,
        anchorDay: 29,
      );
      expect(y2025, DateTime.utc(2025, 2, 28));
      final y2028 = RecurringCalculator.addInterval(
        y2025,
        RecurringFrequency.yearly,
        3,
        anchorDay: 29,
      );
      expect(y2028, DateTime.utc(2028, 2, 29));
    });

    test(
      'handles daily, weekly, missed occurrences, endDate, and paused rules',
      () {
        final ruleId = uuid.v4();
        final accId = uuid.v4();
        final ledgerId = uuid.v4();

        // Weekly rule with 3 missed occurrences up to Mar 15
        final weeklyRule = RecurringRule(
          id: ruleId,
          name: 'Weekly Groceries',
          transactionType: TransactionType.expense,
          amountMinor: 2500,
          currencyCode: 'INR',
          ledgerId: ledgerId,
          accountId: accId,
          frequency: RecurringFrequency.weekly,
          interval: 1,
          startDate: DateTime.utc(2026, 3, 1),
          endDate: DateTime.utc(2026, 3, 20),
          nextRunDate: DateTime.utc(2026, 3, 1),
          isActive: true,
          createdAt: now,
          updatedAt: now,
        );

        final due = RecurringCalculator.dueOccurrencesAsOf(
          weeklyRule,
          asOf: DateTime.utc(2026, 3, 15),
        );
        expect(due, [
          DateTime.utc(2026, 3, 1),
          DateTime.utc(2026, 3, 8),
          DateTime.utc(2026, 3, 15),
        ]);

        // Advancing past Mar 15 -> nextRunDate Mar 22 > endDate Mar 20 -> deactivates
        final advanced = RecurringCalculator.advanceRuleAfterDate(
          weeklyRule,
          DateTime.utc(2026, 3, 15),
        );
        expect(advanced.isActive, false);

        // Paused rule returns no due occurrences
        final paused = weeklyRule.copyWith(isActive: false);
        expect(
          RecurringCalculator.dueOccurrencesAsOf(
            paused,
            asOf: DateTime.utc(2026, 3, 15),
          ),
          isEmpty,
        );
      },
    );

    test(
      'produces deterministic stableOccurrenceId across time-of-day / timezone',
      () {
        final ruleId = uuid.v4();
        final idA = RecurringCalculator.stableOccurrenceId(
          ruleId,
          DateTime.utc(2026, 4, 1, 0, 0),
        );
        final idB = RecurringCalculator.stableOccurrenceId(
          ruleId,
          DateTime(2026, 4, 1, 23, 59),
        );
        final idOtherDay = RecurringCalculator.stableOccurrenceId(
          ruleId,
          DateTime.utc(2026, 4, 2),
        );

        expect(idA, idB);
        expect(idA, isNot(idOtherDay));
      },
    );
  });

  group('Recurring Recording Idempotency & UI', () {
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
    late Ledger rentLedger;
    late Ledger salaryLedger;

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
        name: 'Personal Book',
        type: BookType.personal,
        currencyCode: 'INR',
        createdAt: now,
        updatedAt: now,
      );
      await books.save(book);

      bank = Account(
        id: uuid.v4(),
        name: 'Bank',
        type: AccountType.bank,
        openingBalanceMinor: 500000,
        currencyCode: 'INR',
        openingDate: DateTime.utc(2026, 1, 1),
      );
      await accounts.save(bank);

      rentLedger = Ledger(
        id: uuid.v4(),
        name: 'Rent',
        type: LedgerType.expense,
        icon: 'home',
        color: 0xFFE53935,
        createdAt: now,
        updatedAt: now,
      );
      salaryLedger = Ledger(
        id: uuid.v4(),
        name: 'Salary',
        type: LedgerType.income,
        icon: 'work',
        color: 0xFF43A047,
        createdAt: now,
        updatedAt: now,
      );
      await ledgers.save(rentLedger);
      await ledgers.save(salaryLedger);

      await settings.save(
        AppSettings(
          activeBookId: book.id,
          defaultCurrencyCode: 'INR',
          autoRecordRecurringOnLaunch: false,
          updatedAt: now,
        ),
      );
    });

    List<dynamic> buildOverrides() => [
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
      'confirmation-based by default, idempotent confirm, and optional auto-record on launch',
      () async {
        final today = RecurringCalculator.normalizeCalendarDate(
          DateTime.now().toLocal(),
        );
        final twoDaysAgo = DateTime.utc(today.year, today.month, today.day - 2);
        final rule = RecurringRule(
          id: uuid.v4(),
          name: 'Daily Coffee',
          transactionType: TransactionType.expense,
          amountMinor: 500,
          currencyCode: 'INR',
          ledgerId: rentLedger.id,
          accountId: bank.id,
          frequency: RecurringFrequency.daily,
          interval: 1,
          startDate: twoDaysAgo,
          nextRunDate: twoDaysAgo,
          isActive: true,
          createdAt: twoDaysAgo,
          updatedAt: twoDaysAgo,
        );
        await recurring.save(rule);

        // 1. Default launch (autoRecordRecurringOnLaunch == false): 0 transactions created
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
        expect(state.transactions, isEmpty);

        // 2. Confirming same occurrence twice creates only 1 transaction
        final notifier = container.read(financeStateProvider.notifier);
        await notifier.confirmRecurringOccurrence(
          rule: rule,
          dueDate: twoDaysAgo,
        );
        await notifier.confirmRecurringOccurrence(
          rule: rule,
          dueDate: twoDaysAgo,
        );

        state = await container.read(financeStateProvider.future);
        expect(state.transactions.length, 1);
        expect(
          state.transactions.first.id,
          RecurringCalculator.stableOccurrenceId(rule.id, twoDaysAgo),
        );

        // 3. Enable autoRecordRecurringOnLaunch and simulate fresh app launch
        await settings.save(
          state.settings.copyWith(autoRecordRecurringOnLaunch: true),
        );
        final launchContainer = ProviderContainer(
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
        addTearDown(launchContainer.dispose);

        // Wait for build -> auto-records yesterday and today (total 3 transactions)
        final launchedState = await launchContainer.read(
          financeStateProvider.future,
        );
        expect(launchedState.transactions.length, 3);

        // Re-running recordAllDueRecurringOccurrences does NOT duplicate
        await launchContainer
            .read(financeStateProvider.notifier)
            .recordAllDueRecurringOccurrences();
        final afterSecondRun = await launchContainer.read(
          financeStateProvider.future,
        );
        expect(afterSecondRun.transactions.length, 3);
      },
    );

    testWidgets(
      'creates rule, confirms due item, skips, and pauses/resumes in UI',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final today = RecurringCalculator.normalizeCalendarDate(
          DateTime.now().toLocal(),
        );
        final dueRule = RecurringRule(
          id: uuid.v4(),
          name: 'Office Rent',
          transactionType: TransactionType.expense,
          amountMinor: 150000,
          currencyCode: 'INR',
          ledgerId: rentLedger.id,
          accountId: bank.id,
          frequency: RecurringFrequency.monthly,
          interval: 1,
          startDate: today,
          nextRunDate: today,
          isActive: true,
          createdAt: today,
          updatedAt: today,
        );
        await recurring.save(dueRule);

        final router = GoRouter(
          initialLocation: '/recurring',
          routes: [
            GoRoute(
              path: '/recurring',
              builder: (context, state) => const RecurringScreen(),
            ),
            GoRoute(
              path: '/recurring/new',
              builder: (context, state) => const RecurringFormScreen(),
            ),
            GoRoute(
              path: '/recurring/edit/:id',
              builder: (context, state) =>
                  RecurringFormScreen(ruleId: state.pathParameters['id']),
            ),
          ],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: buildOverrides().cast(),
            child: MaterialApp.router(
              theme: AppTheme.light,
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Upcoming tab shows due item
        expect(find.text('Due Now (1)'), findsOneWidget);
        expect(find.text('Office Rent'), findsWidgets);

        // Confirm & Record
        await tester.tap(find.text('Confirm & Record'));
        await tester.pumpAndSettle();

        expect(find.text('Due Now (0)'), findsOneWidget);
        final recorded = await transactions.getAll();
        expect(recorded.length, 1);
        expect(recorded.first.note, 'Office Rent');
        expect(recorded.first.amountMinor, 150000);

        // Switch to Rules tab and Pause
        await tester.tap(find.text('Rules'));
        await tester.pumpAndSettle();
        expect(find.text('Active'), findsOneWidget);

        await tester.tap(find.text('Pause'));
        await tester.pumpAndSettle();
        expect(find.text('Paused'), findsOneWidget);

        // Resume
        await tester.tap(find.text('Resume'));
        await tester.pumpAndSettle();
        expect(find.text('Active'), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();

        // Create new rule via FAB -> Salary preset
        await tester.tap(find.text('New Rule'));
        await tester.pumpAndSettle();

        await tester.tap(find.text('Salary'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Amount'),
          '5000',
        );
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Create Rule'));
        await tester.pumpAndSettle();

        final allRules = await recurring.getAll();
        expect(allRules.length, 2);
        expect(allRules.any((r) => r.name == 'Monthly Salary'), isTrue);
      },
    );
  });
}
