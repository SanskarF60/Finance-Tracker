import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/domain_rules.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:uuid/uuid.dart';

void main() {
  const uuid = Uuid();
  final t0 = DateTime.utc(2026, 12, 1, 10, 0);
  final t1 = DateTime.utc(2026, 12, 2, 12, 0);

  group('All 9 Domain Models: Serialization, Equality & copyWith', () {
    test('FinanceBook round-trip, equality, and copyWith', () {
      final book = FinanceBook(
        id: uuid.v4(),
        name: 'Personal',
        type: BookType.personal,
        currencyCode: 'usd',
        createdAt: t0,
        updatedAt: t1,
      );
      expect(book.currencyCode, 'USD');
      final decoded = FinanceBook.fromJson(book.toJson());
      expect(decoded, book);
      expect(decoded.hashCode, book.hashCode);
      expect(book.copyWith(isArchived: true).isArchived, isTrue);
    });

    test('Ledger round-trip, equality, and copyWith', () {
      final parentId = uuid.v4();
      final ledger = Ledger(
        id: uuid.v4(),
        name: 'Coffee',
        parentId: parentId,
        type: LedgerType.expense,
        icon: 'coffee',
        color: 0xFF6D28D9,
        allowChildren: false,
        sortOrder: 2,
        createdAt: t0,
        updatedAt: t1,
      );
      final decoded = Ledger.fromJson(ledger.toJson());
      expect(decoded, ledger);
      expect(decoded.hashCode, ledger.hashCode);
      expect(ledger.copyWith(clearParentId: true).parentId, isNull);
    });

    test('Account round-trip, equality, and negative opening balance', () {
      final account = Account(
        id: uuid.v4(),
        name: 'Credit Card',
        type: AccountType.card,
        openingBalanceMinor: -50000,
        currencyCode: 'USD',
        openingDate: t0,
      );
      final decoded = Account.fromJson(account.toJson());
      expect(decoded, account);
      expect(decoded.openingBalanceMinor, -50000);
      expect(account.copyWith(isArchived: true).isArchived, isTrue);
    });

    test(
      'Transaction round-trip for income, expense, transfer, and adjustment',
      () {
        final acc1 = uuid.v4();
        final acc2 = uuid.v4();
        final ledgerId = uuid.v4();
        final contactId = uuid.v4();

        final expense = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 1250,
          currencyCode: 'USD',
          ledgerId: ledgerId,
          accountId: acc1,
          contactId: contactId,
          transactionDate: t0,
          note: 'Lunch',
          referenceNumber: 'INV-101',
          createdAt: t0,
          updatedAt: t1,
        );
        expect(Transaction.fromJson(expense.toJson()), expense);

        final transfer = Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 5000,
          currencyCode: 'USD',
          accountId: acc1,
          destinationAccountId: acc2,
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t1,
        );
        expect(Transaction.fromJson(transfer.toJson()), transfer);

        final adjustment = Transaction(
          id: uuid.v4(),
          type: TransactionType.adjustment,
          amountMinor: -300,
          currencyCode: 'USD',
          ledgerId: ledgerId,
          accountId: acc1,
          transactionDate: t0,
          note: 'Bank fee reconciliation',
          createdAt: t0,
          updatedAt: t1,
        );
        expect(Transaction.fromJson(adjustment.toJson()), adjustment);
      },
    );

    test('Budget round-trip and copyWith', () {
      final budget = Budget(
        id: uuid.v4(),
        ledgerId: uuid.v4(),
        amountMinor: 100000,
        periodType: BudgetPeriodType.monthly,
        startDate: t0,
        endDate: t1,
        cycleStartDay: 1,
      );
      final decoded = Budget.fromJson(budget.toJson());
      expect(decoded, budget);
      expect(budget.copyWith(clearCycleStartDay: true).cycleStartDay, isNull);
    });

    test('Contact round-trip and copyWith', () {
      final contact = Contact(
        id: uuid.v4(),
        name: 'Acme Corp',
        type: ContactType.vendor,
        email: 'billing@acme.example',
        phone: '+15550100',
        notes: 'Net 30',
        createdAt: t0,
        updatedAt: t1,
      );
      expect(Contact.fromJson(contact.toJson()), contact);
      expect(contact.copyWith(clearEmail: true).email, isNull);
    });

    test('RecurringRule round-trip and copyWith', () {
      final rule = RecurringRule(
        id: uuid.v4(),
        name: 'Office Rent',
        transactionType: TransactionType.expense,
        amountMinor: 250000,
        currencyCode: 'USD',
        ledgerId: uuid.v4(),
        accountId: uuid.v4(),
        frequency: RecurringFrequency.monthly,
        interval: 1,
        startDate: t0,
        endDate: t1,
        nextRunDate: t0,
        createdAt: t0,
        updatedAt: t1,
      );
      expect(RecurringRule.fromJson(rule.toJson()), rule);
      expect(rule.copyWith(clearEndDate: true).endDate, isNull);
    });

    test('AccountingEntry round-trip and copyWith', () {
      final entry = AccountingEntry(
        id: uuid.v4(),
        transactionId: uuid.v4(),
        accountId: uuid.v4(),
        ledgerId: uuid.v4(),
        direction: AccountingEntryDirection.debit,
        amountMinor: 1500,
        currencyCode: 'USD',
        entryDate: t0,
        memo: 'Reconciled',
        isAdjustment: true,
        createdAt: t0,
      );
      expect(AccountingEntry.fromJson(entry.toJson()), entry);
      expect(entry.copyWith(clearMemo: true).memo, isNull);
    });

    test('AppSettings round-trip and copyWith', () {
      final settings = AppSettings(
        themePreference: AppThemePreference.dark,
        activeBookId: uuid.v4(),
        defaultCurrencyCode: 'EUR',
        firstDayOfWeek: DateTime.sunday,
        updatedAt: t0,
      );
      expect(AppSettings.fromJson(settings.toJson()), settings);
      expect(settings.copyWith(clearActiveBookId: true).activeBookId, isNull);
    });
  });

  group('Validation & Financial Invariants', () {
    test('rejects invalid UUIDs, empty names, and invalid currencies', () {
      expect(
        () => FinanceBook(
          id: 'not-a-uuid',
          name: 'Book',
          type: BookType.personal,
          currencyCode: 'USD',
          createdAt: t0,
          updatedAt: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => Account(
          id: uuid.v4(),
          name: '   ',
          type: AccountType.cash,
          openingBalanceMinor: 0,
          currencyCode: 'USD',
          openingDate: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => Account(
          id: uuid.v4(),
          name: 'Cash',
          type: AccountType.cash,
          openingBalanceMinor: 0,
          currencyCode: 'US',
          openingDate: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );
    });

    test('rejects invalid amounts and self-transfers', () {
      final acc = uuid.v4();
      final ledger = uuid.v4();

      expect(
        () => Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 0,
          currencyCode: 'USD',
          ledgerId: ledger,
          accountId: acc,
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );

      expect(
        () => Transaction(
          id: uuid.v4(),
          type: TransactionType.adjustment,
          amountMinor: 0,
          currencyCode: 'USD',
          ledgerId: ledger,
          accountId: acc,
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );

      expect(
        () => Transaction(
          id: uuid.v4(),
          type: TransactionType.transfer,
          amountMinor: 1000,
          currencyCode: 'USD',
          accountId: acc,
          destinationAccountId: acc,
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );

      expect(
        () => Transaction(
          id: uuid.v4(),
          type: TransactionType.income,
          amountMinor: 1000,
          currencyCode: 'USD',
          ledgerId: ledger,
          accountId: acc,
          destinationAccountId: uuid.v4(),
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );
    });

    test('rejects invalid date ranges and out-of-bounds fields', () {
      expect(
        () => Budget(
          id: uuid.v4(),
          ledgerId: uuid.v4(),
          amountMinor: 1000,
          periodType: BudgetPeriodType.monthly,
          startDate: t1,
          endDate: t0,
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => Budget(
          id: uuid.v4(),
          ledgerId: uuid.v4(),
          amountMinor: 1000,
          periodType: BudgetPeriodType.monthly,
          startDate: t0,
          endDate: t1,
          cycleStartDay: 32,
        ),
        throwsA(isA<DomainValidationException>()),
      );
      expect(
        () => AppSettings(firstDayOfWeek: 8, updatedAt: t0),
        throwsA(isA<DomainValidationException>()),
      );
    });

    test('rejects unknown enum values during JSON deserialization', () {
      expect(
        () => Account.fromJson({
          'id': uuid.v4(),
          'name': 'Wallet',
          'type': 'crypto_unknown',
          'openingBalanceMinor': 0,
          'currencyCode': 'USD',
          'openingDate': t0.toIso8601String(),
        }),
        throwsA(isA<DomainValidationException>()),
      );
    });
  });

  group('LedgerHierarchyRules & TransactionRules', () {
    test(
      'prevents cyclic ledger relationships and enforces hierarchy rules',
      () {
        final idA = uuid.v4();
        final idB = uuid.v4();
        final idC = uuid.v4();

        final a = Ledger(
          id: idA,
          name: 'A',
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        final b = Ledger(
          id: idB,
          name: 'B',
          parentId: idA,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );
        final c = Ledger(
          id: idC,
          name: 'C',
          parentId: idB,
          type: LedgerType.expense,
          icon: 'folder',
          color: 0xFF6D28D9,
          createdAt: t0,
          updatedAt: t0,
        );

        LedgerHierarchyRules.validateAll([a, b, c]);

        expect(
          LedgerHierarchyRules.wouldCreateCycle(
            [a, b, c],
            ledgerId: idA,
            candidateParentId: idC,
          ),
          isTrue,
        );

        final cyclicA = a.copyWith(parentId: idC);
        expect(
          () => LedgerHierarchyRules.validateAll([cyclicA, b, c]),
          throwsA(isA<DomainValidationException>()),
        );

        final mismatchedType = Ledger(
          id: uuid.v4(),
          name: 'Salary',
          parentId: idA,
          type: LedgerType.income,
          icon: 'cash',
          color: 0xFF15803D,
          createdAt: t0,
          updatedAt: t0,
        );
        expect(
          () => LedgerHierarchyRules.validateParentAssignment(mismatchedType, [
            a,
            mismatchedType,
          ]),
          throwsA(isA<DomainValidationException>()),
        );
      },
    );

    test(
      'enforces book currency, active status, and ledger type on transactions',
      () {
        final book = FinanceBook(
          id: uuid.v4(),
          name: 'Main',
          type: BookType.personal,
          currencyCode: 'USD',
          createdAt: t0,
          updatedAt: t0,
        );
        final account = Account(
          id: uuid.v4(),
          name: 'Checking',
          type: AccountType.bank,
          openingBalanceMinor: 10000,
          currencyCode: 'USD',
          openingDate: t0,
        );
        final expenseLedger = Ledger(
          id: uuid.v4(),
          name: 'Food',
          type: LedgerType.expense,
          icon: 'food',
          color: 0xFFDC2626,
          createdAt: t0,
          updatedAt: t0,
        );
        final incomeLedger = Ledger(
          id: uuid.v4(),
          name: 'Salary',
          type: LedgerType.income,
          icon: 'salary',
          color: 0xFF15803D,
          createdAt: t0,
          updatedAt: t0,
        );

        final validTx = Transaction(
          id: uuid.v4(),
          type: TransactionType.expense,
          amountMinor: 500,
          currencyCode: 'USD',
          ledgerId: expenseLedger.id,
          accountId: account.id,
          transactionDate: t0,
          createdAt: t0,
          updatedAt: t0,
        );

        TransactionRules.validateRelationships(
          transaction: validTx,
          book: book,
          sourceAccount: account,
          ledger: expenseLedger,
        );

        expect(
          () => TransactionRules.validateRelationships(
            transaction: validTx.copyWith(currencyCode: 'EUR'),
            book: book,
            sourceAccount: account,
            ledger: expenseLedger,
          ),
          throwsA(isA<DomainValidationException>()),
        );

        expect(
          () => TransactionRules.validateRelationships(
            transaction: validTx.copyWith(ledgerId: incomeLedger.id),
            book: book,
            sourceAccount: account,
            ledger: incomeLedger,
          ),
          throwsA(isA<DomainValidationException>()),
        );

        expect(
          () => TransactionRules.validateRelationships(
            transaction: validTx,
            book: book,
            sourceAccount: account.copyWith(isArchived: true),
            ledger: expenseLedger,
          ),
          throwsA(isA<DomainValidationException>()),
        );
      },
    );
  });
}
