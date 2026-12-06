import 'package:my_expense_book/domain/entities/transaction.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';

/// In-memory index of [Transaction] records by date, ledger, and account.
class TransactionIndex {
  TransactionIndex(Iterable<Transaction> transactions) {
    final sorted = transactions.toList()
      ..sort((a, b) {
        final dateCmp = b.transactionDate.compareTo(a.transactionDate);
        if (dateCmp != 0) return dateCmp;
        return b.createdAt.compareTo(a.createdAt);
      });

    final byLedger = <String, List<Transaction>>{};
    final byAccount = <String, List<Transaction>>{};
    final byMonth = <String, List<Transaction>>{};

    for (final tx in sorted) {
      if (tx.ledgerId != null) {
        byLedger.putIfAbsent(tx.ledgerId!, () => []).add(tx);
      }

      byAccount.putIfAbsent(tx.accountId, () => []).add(tx);
      if (tx.destinationAccountId != null &&
          tx.destinationAccountId != tx.accountId) {
        byAccount.putIfAbsent(tx.destinationAccountId!, () => []).add(tx);
      }

      final monthKey =
          '${tx.transactionDate.year}-${tx.transactionDate.month.toString().padLeft(2, '0')}';
      byMonth.putIfAbsent(monthKey, () => []).add(tx);
    }

    byDateDesc = List.unmodifiable(sorted);
    _byLedger = {
      for (final e in byLedger.entries) e.key: List.unmodifiable(e.value),
    };
    _byAccount = {
      for (final e in byAccount.entries) e.key: List.unmodifiable(e.value),
    };
    _byMonth = {
      for (final e in byMonth.entries) e.key: List.unmodifiable(e.value),
    };
  }

  late final List<Transaction> byDateDesc;
  late final Map<String, List<Transaction>> _byLedger;
  late final Map<String, List<Transaction>> _byAccount;
  late final Map<String, List<Transaction>> _byMonth;

  List<Transaction> byLedger(String ledgerId) =>
      _byLedger[ledgerId] ?? const [];

  List<Transaction> byAccount(String accountId) =>
      _byAccount[accountId] ?? const [];

  List<Transaction> byMonthKey(String monthKey) =>
      _byMonth[monthKey] ?? const [];

  /// Returns all transactions in [ledgerId] or any of its descendants,
  /// counting each transaction at most once.
  List<Transaction> byLedgerSubtree(String ledgerId, LedgerTreeIndex tree) {
    final ids = tree.subtreeIds(ledgerId);
    final seen = <String>{};
    final result = <Transaction>[];
    for (final tx in byDateDesc) {
      if (tx.ledgerId != null && ids.contains(tx.ledgerId) && seen.add(tx.id)) {
        result.add(tx);
      }
    }
    return List.unmodifiable(result);
  }

  List<Transaction> inDateRange(DateTime start, DateTime end) {
    final s = start.toUtc();
    final e = end.toUtc();
    return List.unmodifiable(
      byDateDesc.where(
        (tx) =>
            !tx.transactionDate.isBefore(s) && !tx.transactionDate.isAfter(e),
      ),
    );
  }
}
