import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:uuid/uuid.dart';

enum AccountingOperationType {
  assetAcquisition('Asset Acquisition'),
  loanReceived('Loan Received'),
  loanRepayment('Loan Repayment'),
  ownerContribution('Owner Contribution'),
  ownerWithdrawal('Owner Withdrawal'),
  receivableRecorded('Record Receivable'),
  payableRecorded('Record Payable');

  const AccountingOperationType(this.label);
  final String label;
}

class BalanceSheetSnapshot {
  const BalanceSheetSnapshot({
    required this.asOfDateUtc,
    required this.assetsMinor,
    required this.liabilitiesMinor,
    required this.equityMinor,
    required this.receivablesMinor,
    required this.payablesMinor,
    required this.assetAccounts,
    required this.liabilityAccounts,
    required this.totalDebitsMinor,
    required this.totalCreditsMinor,
  });

  final DateTime asOfDateUtc;
  final int assetsMinor;
  final int liabilitiesMinor;
  final int equityMinor;
  final int receivablesMinor;
  final int payablesMinor;
  final List<(Account, int)> assetAccounts;
  final List<(Account, int)> liabilityAccounts;
  final int totalDebitsMinor;
  final int totalCreditsMinor;

  bool get isEquationBalanced => assetsMinor == liabilitiesMinor + equityMinor;
  bool get areEntriesBalanced => totalDebitsMinor == totalCreditsMinor;
  bool get isEmpty =>
      assetAccounts.isEmpty &&
      liabilityAccounts.isEmpty &&
      receivablesMinor == 0 &&
      payablesMinor == 0;
}

/// Lightweight double-entry accounting engine backed by [AccountingEntry]
/// records in JSON storage.
///
/// Every operation produces balanced entries where total debits == total credits.
class AccountingEngine {
  const AccountingEngine._();

  static const _uuid = Uuid();

  // Deterministic UUID v5 IDs for structural accounting ledgers.
  static final String openingEquityLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:opening_equity',
  );
  static final String ownerEquityLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:owner_equity',
  );
  static final String assetClearingLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:asset_clearing',
  );
  static final String liabilityClearingLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:liability_clearing',
  );
  static final String receivableLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:receivable',
  );
  static final String payableLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:payable',
  );
  static final String transferClearingLedgerId = _uuid.v5(
    Namespace.url.value,
    'system:ledger:transfer_clearing',
  );

  static final Set<String> systemLedgerIds = {
    openingEquityLedgerId,
    ownerEquityLedgerId,
    assetClearingLedgerId,
    liabilityClearingLedgerId,
    receivableLedgerId,
    payableLedgerId,
    transferClearingLedgerId,
  };

  static bool isSystemLedgerId(String ledgerId) =>
      systemLedgerIds.contains(ledgerId);

  static String deterministicEntryId(String key) =>
      _uuid.v5(Namespace.url.value, 'accounting_entry:$key');

  /// Returns the structural system ledgers required for double-entry posting
  /// (archived so they don't clutter user expense/income category pickers).
  static List<Ledger> systemLedgers(DateTime nowUtc) {
    final ts = nowUtc.toUtc();
    return [
      Ledger(
        id: openingEquityLedgerId,
        name: 'Opening Balance Equity',
        type: LedgerType.equity,
        icon: 'account_balance',
        color: 0xFF546E7A,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: ownerEquityLedgerId,
        name: 'Owner Capital',
        type: LedgerType.equity,
        icon: 'person',
        color: 0xFF5E35B1,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: assetClearingLedgerId,
        name: 'Asset Accounts',
        type: LedgerType.asset,
        icon: 'account_balance_wallet',
        color: 0xFF2E7D32,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: liabilityClearingLedgerId,
        name: 'Loan & Card Liabilities',
        type: LedgerType.liability,
        icon: 'credit_card',
        color: 0xFFC62828,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: receivableLedgerId,
        name: 'Accounts Receivable',
        type: LedgerType.asset,
        icon: 'call_received',
        color: 0xFF00897B,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: payableLedgerId,
        name: 'Accounts Payable',
        type: LedgerType.liability,
        icon: 'call_made',
        color: 0xFFD84315,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
      Ledger(
        id: transferClearingLedgerId,
        name: 'Account Transfers',
        type: LedgerType.asset,
        icon: 'swap_horiz',
        color: 0xFF1565C0,
        isArchived: true,
        createdAt: ts,
        updatedAt: ts,
      ),
    ];
  }

  static bool isLiabilityAccountType(AccountType type) =>
      type == AccountType.loan || type == AccountType.card;

  /// Generates a balanced debit/credit pair for an account's opening balance.
  static List<AccountingEntry> deriveOpeningBalanceEntries(Account account) {
    if (account.openingBalanceMinor == 0) return const [];
    final absAmount = account.openingBalanceMinor.abs();
    final isLiability = isLiabilityAccountType(account.type);
    final isPositive = account.openingBalanceMinor > 0;

    // Normal asset opening: Debit Asset, Credit Opening Equity.
    // Normal liability opening: Debit Opening Equity, Credit Liability.
    final debitLedger = (isLiability == isPositive)
        ? openingEquityLedgerId
        : assetClearingLedgerId;
    final creditLedger = (isLiability == isPositive)
        ? liabilityClearingLedgerId
        : openingEquityLedgerId;

    return [
      AccountingEntry(
        id: deterministicEntryId('opening:${account.id}:debit'),
        accountId: account.id,
        ledgerId: debitLedger,
        direction: AccountingEntryDirection.debit,
        amountMinor: absAmount,
        currencyCode: account.currencyCode,
        entryDate: account.openingDate,
        memo: 'Opening balance (${account.name})',
        createdAt: account.openingDate,
      ),
      AccountingEntry(
        id: deterministicEntryId('opening:${account.id}:credit'),
        accountId: account.id,
        ledgerId: creditLedger,
        direction: AccountingEntryDirection.credit,
        amountMinor: absAmount,
        currencyCode: account.currencyCode,
        entryDate: account.openingDate,
        memo: 'Opening balance (${account.name})',
        createdAt: account.openingDate,
      ),
    ];
  }

  /// Generates a balanced debit/credit pair for a [Transaction].
  static List<AccountingEntry> deriveEntriesForTransaction(Transaction tx) {
    final absAmount = tx.amountMinor.abs();
    if (absAmount == 0) return const [];

    switch (tx.type) {
      case TransactionType.income:
        final ledgerId = tx.ledgerId ?? ownerEquityLedgerId;
        return [
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:debit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: assetClearingLedgerId,
            direction: AccountingEntryDirection.debit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Income',
            createdAt: tx.createdAt,
          ),
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:credit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: ledgerId,
            direction: AccountingEntryDirection.credit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Income',
            createdAt: tx.createdAt,
          ),
        ];

      case TransactionType.expense:
        final ledgerId = tx.ledgerId ?? assetClearingLedgerId;
        return [
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:debit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: ledgerId,
            direction: AccountingEntryDirection.debit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Expense',
            createdAt: tx.createdAt,
          ),
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:credit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: assetClearingLedgerId,
            direction: AccountingEntryDirection.credit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Expense',
            createdAt: tx.createdAt,
          ),
        ];

      case TransactionType.transfer:
        final destId = tx.destinationAccountId ?? tx.accountId;
        return [
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:debit'),
            transactionId: tx.id,
            accountId: destId,
            ledgerId: transferClearingLedgerId,
            direction: AccountingEntryDirection.debit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Transfer in',
            createdAt: tx.createdAt,
          ),
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:credit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: transferClearingLedgerId,
            direction: AccountingEntryDirection.credit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Transfer out',
            createdAt: tx.createdAt,
          ),
        ];

      case TransactionType.adjustment:
        final ledgerId = tx.ledgerId ?? openingEquityLedgerId;
        final isPositive = tx.amountMinor > 0;
        return [
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:debit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: isPositive ? assetClearingLedgerId : ledgerId,
            direction: AccountingEntryDirection.debit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Adjustment',
            isAdjustment: true,
            createdAt: tx.createdAt,
          ),
          AccountingEntry(
            id: deterministicEntryId('tx:${tx.id}:credit'),
            transactionId: tx.id,
            accountId: tx.accountId,
            ledgerId: isPositive ? ledgerId : assetClearingLedgerId,
            direction: AccountingEntryDirection.credit,
            amountMinor: absAmount,
            currencyCode: tx.currencyCode,
            entryDate: tx.transactionDate,
            memo: tx.note ?? 'Adjustment',
            isAdjustment: true,
            createdAt: tx.createdAt,
          ),
        ];
    }
  }

  /// Creates balanced entries for explicit advanced accounting operations.
  static List<AccountingEntry> buildOperationEntries({
    required String operationId,
    required AccountingOperationType operationType,
    required String primaryAccountId,
    String? secondaryAccountId,
    String? contactId,
    required int amountMinor,
    required String currencyCode,
    required DateTime entryDate,
    String? memo,
  }) {
    final now = DateTime.now().toUtc();
    final effectiveSecondary = secondaryAccountId ?? primaryAccountId;

    final (
      String debitAcc,
      String debitLedger,
      String creditAcc,
      String creditLedger,
    ) = switch (operationType) {
      AccountingOperationType.assetAcquisition => (
        effectiveSecondary,
        assetClearingLedgerId,
        primaryAccountId,
        assetClearingLedgerId,
      ),
      AccountingOperationType.loanReceived => (
        primaryAccountId,
        assetClearingLedgerId,
        effectiveSecondary,
        liabilityClearingLedgerId,
      ),
      AccountingOperationType.loanRepayment => (
        effectiveSecondary,
        liabilityClearingLedgerId,
        primaryAccountId,
        assetClearingLedgerId,
      ),
      AccountingOperationType.ownerContribution => (
        primaryAccountId,
        assetClearingLedgerId,
        primaryAccountId,
        ownerEquityLedgerId,
      ),
      AccountingOperationType.ownerWithdrawal => (
        primaryAccountId,
        ownerEquityLedgerId,
        primaryAccountId,
        assetClearingLedgerId,
      ),
      AccountingOperationType.receivableRecorded => (
        primaryAccountId,
        receivableLedgerId,
        primaryAccountId,
        ownerEquityLedgerId,
      ),
      AccountingOperationType.payableRecorded => (
        primaryAccountId,
        ownerEquityLedgerId,
        primaryAccountId,
        payableLedgerId,
      ),
    };

    final label = memo?.trim().isNotEmpty == true
        ? memo!.trim()
        : operationType.label;

    return [
      AccountingEntry(
        id: deterministicEntryId('op:$operationId:debit'),
        accountId: debitAcc,
        ledgerId: debitLedger,
        contactId: contactId,
        direction: AccountingEntryDirection.debit,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        entryDate: entryDate,
        memo: label,
        createdAt: now,
      ),
      AccountingEntry(
        id: deterministicEntryId('op:$operationId:credit'),
        accountId: creditAcc,
        ledgerId: creditLedger,
        contactId: contactId,
        direction: AccountingEntryDirection.credit,
        amountMinor: amountMinor,
        currencyCode: currencyCode,
        entryDate: entryDate,
        memo: label,
        createdAt: now,
      ),
    ];
  }

  /// Verifies that total debits equal total credits for [entries].
  static bool verifyBalanced(Iterable<AccountingEntry> entries) {
    var debits = 0;
    var credits = 0;
    for (final e in entries) {
      if (e.direction == AccountingEntryDirection.debit) {
        debits += e.amountMinor;
      } else {
        credits += e.amountMinor;
      }
    }
    return debits == credits;
  }

  /// Computes a Balance Sheet as of [asOfDate] from real local accounts,
  /// transactions up to [asOfDate], and explicit receivable/payable records.
  ///
  /// Never uses budgets as asset values and never fabricates missing
  /// liabilities or receivables.
  static BalanceSheetSnapshot computeBalanceSheet({
    required List<Account> accounts,
    required List<Transaction> transactions,
    required List<AccountingEntry> accountingEntries,
    required DateTime asOfDate,
  }) {
    final cutoff = DateTime.utc(
      asOfDate.year,
      asOfDate.month,
      asOfDate.day,
      23,
      59,
      59,
      999,
    );

    final activeAccounts = accounts.where((a) => !a.isArchived).toList();
    final txsAsOf = transactions
        .where((t) => !t.transactionDate.isAfter(cutoff))
        .toList();
    final balances = FinancialCalculator.allAccountBalancesMinor(
      activeAccounts,
      txsAsOf,
    );

    final assetRows = <(Account, int)>[];
    final liabilityRows = <(Account, int)>[];
    var assetsMinor = 0;
    var liabilitiesMinor = 0;

    for (final acc in activeAccounts) {
      final bal = balances[acc.id] ?? acc.openingBalanceMinor;
      if (isLiabilityAccountType(acc.type) || bal < 0) {
        final liab = bal < 0 ? bal.abs() : bal;
        liabilitiesMinor += liab;
        liabilityRows.add((acc, liab));
      } else {
        assetsMinor += bal;
        assetRows.add((acc, bal));
      }
    }

    // Explicit receivables and payables from posted AccountingEntry records
    var receivablesMinor = 0;
    var payablesMinor = 0;
    var totalDebits = 0;
    var totalCredits = 0;

    for (final entry in accountingEntries) {
      if (entry.entryDate.isAfter(cutoff)) continue;
      if (entry.direction == AccountingEntryDirection.debit) {
        totalDebits += entry.amountMinor;
        if (entry.ledgerId == receivableLedgerId) {
          receivablesMinor += entry.amountMinor;
        } else if (entry.ledgerId == payableLedgerId) {
          payablesMinor -= entry.amountMinor;
        }
      } else {
        totalCredits += entry.amountMinor;
        if (entry.ledgerId == receivableLedgerId) {
          receivablesMinor -= entry.amountMinor;
        } else if (entry.ledgerId == payableLedgerId) {
          payablesMinor += entry.amountMinor;
        }
      }
    }

    if (receivablesMinor > 0) {
      assetsMinor += receivablesMinor;
    }
    if (payablesMinor > 0) {
      liabilitiesMinor += payablesMinor;
    }

    final equityMinor = assetsMinor - liabilitiesMinor;

    return BalanceSheetSnapshot(
      asOfDateUtc: cutoff,
      assetsMinor: assetsMinor,
      liabilitiesMinor: liabilitiesMinor,
      equityMinor: equityMinor,
      receivablesMinor: receivablesMinor > 0 ? receivablesMinor : 0,
      payablesMinor: payablesMinor > 0 ? payablesMinor : 0,
      assetAccounts: List.unmodifiable(assetRows),
      liabilityAccounts: List.unmodifiable(liabilityRows),
      totalDebitsMinor: totalDebits,
      totalCreditsMinor: totalCredits,
    );
  }
}
