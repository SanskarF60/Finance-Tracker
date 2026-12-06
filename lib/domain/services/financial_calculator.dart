import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Pure integer minor-unit financial derivation engine.
///
/// Derived balances and totals are never stored as authoritative values.
abstract final class FinancialCalculator {
  /// Derives the current balance of [account] in integer minor units.
  ///
  /// - Opening balance is the starting point (not counted as income).
  /// - Income increases account balance; expense decreases it.
  /// - Transfers move money out of [Transaction.accountId] and into
  ///   [Transaction.destinationAccountId].
  /// - Explicit [TransactionType.adjustment] adds its signed [amountMinor].
  static int accountBalanceMinor(
    Account account,
    Iterable<Transaction> transactions,
  ) {
    var balance = account.openingBalanceMinor;

    for (final tx in transactions) {
      switch (tx.type) {
        case TransactionType.income:
          if (tx.accountId == account.id) {
            balance += tx.amountMinor;
          }
        case TransactionType.expense:
          if (tx.accountId == account.id) {
            balance -= tx.amountMinor;
          }
        case TransactionType.transfer:
          if (tx.accountId == account.id) {
            balance -= tx.amountMinor;
          }
          if (tx.destinationAccountId == account.id) {
            balance += tx.amountMinor;
          }
        case TransactionType.adjustment:
          if (tx.accountId == account.id) {
            balance += tx.amountMinor;
          }
      }
    }

    return balance;
  }

  /// Derives a map of `accountId -> balanceMinor` for all [accounts].
  static Map<String, int> allAccountBalancesMinor(
    Iterable<Account> accounts,
    Iterable<Transaction> transactions,
  ) {
    return {
      for (final account in accounts)
        account.id: accountBalanceMinor(account, transactions),
    };
  }

  /// Derives total spending (expenses only, excluding transfers) for [ledgerId]
  /// rolled up across all descendant sub-ledgers.
  ///
  /// Each transaction is counted at most once.
  static int ledgerSpendingMinor(
    String ledgerId,
    LedgerTreeIndex tree,
    Iterable<Transaction> transactions, {
    DateTime? start,
    DateTime? end,
  }) {
    final subtree = tree.subtreeIds(ledgerId);
    final seen = <String>{};
    var total = 0;

    for (final tx in transactions) {
      if (tx.type != TransactionType.expense) continue;
      if (tx.ledgerId == null || !subtree.contains(tx.ledgerId)) continue;
      if (start != null && tx.transactionDate.isBefore(start.toUtc())) continue;
      if (end != null && tx.transactionDate.isAfter(end.toUtc())) continue;
      if (seen.add(tx.id)) {
        total += tx.amountMinor;
      }
    }

    return total;
  }

  /// Derives total income across [transactions] (excluding transfers & opening balances).
  static int totalIncomeMinor(
    Iterable<Transaction> transactions, {
    DateTime? start,
    DateTime? end,
  }) {
    var total = 0;
    for (final tx in transactions) {
      if (tx.type != TransactionType.income) continue;
      if (start != null && tx.transactionDate.isBefore(start.toUtc())) continue;
      if (end != null && tx.transactionDate.isAfter(end.toUtc())) continue;
      total += tx.amountMinor;
    }
    return total;
  }

  /// Derives total expense across [transactions] (excluding transfers).
  static int totalExpenseMinor(
    Iterable<Transaction> transactions, {
    DateTime? start,
    DateTime? end,
  }) {
    var total = 0;
    for (final tx in transactions) {
      if (tx.type != TransactionType.expense) continue;
      if (start != null && tx.transactionDate.isBefore(start.toUtc())) continue;
      if (end != null && tx.transactionDate.isAfter(end.toUtc())) continue;
      total += tx.amountMinor;
    }
    return total;
  }

  /// Derives net worth across [accounts] and [transactions].
  static int netWorthMinor(
    Iterable<Account> accounts,
    Iterable<Transaction> transactions,
  ) {
    var total = 0;
    for (final account in accounts) {
      total += accountBalanceMinor(account, transactions);
    }
    return total;
  }
}
