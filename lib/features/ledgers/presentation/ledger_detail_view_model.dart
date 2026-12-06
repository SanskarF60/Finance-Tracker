import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

class LedgerBreakdownBar {
  const LedgerBreakdownBar({
    required this.label,
    required this.amountMinor,
    required this.colorValue,
    required this.sharePercent,
    this.ledgerId,
  });

  final String label;
  final int amountMinor;
  final int colorValue;
  final int sharePercent;
  final String? ledgerId;
}

class LedgerMonthlyPoint {
  const LedgerMonthlyPoint({
    required this.monthKey,
    required this.label,
    required this.amountMinor,
  });

  final String monthKey;
  final String label;
  final int amountMinor;
}

class LedgerDetailData {
  const LedgerDetailData({
    required this.ledger,
    required this.breadcrumbChain,
    required this.directSubLedgers,
    required this.subLedgerTotalsMinor,
    required this.directTotalMinor,
    required this.rolledUpTotalMinor,
    required this.budgetStatus,
    required this.directTransactions,
    required this.descendantTransactions,
    required this.breakdownBars,
    required this.monthlyTrend,
  });

  final Ledger ledger;
  final List<Ledger> breadcrumbChain;
  final List<Ledger> directSubLedgers;
  final Map<String, int> subLedgerTotalsMinor;
  final int directTotalMinor;
  final int rolledUpTotalMinor;
  final BudgetStatus? budgetStatus;
  final List<Transaction> directTransactions;
  final List<Transaction> descendantTransactions;
  final List<LedgerBreakdownBar> breakdownBars;
  final List<LedgerMonthlyPoint> monthlyTrend;
}

abstract final class LedgerDetailViewModel {
  static LedgerDetailData? compute({
    required FinanceState state,
    required String ledgerId,
  }) {
    final ledger = state.ledgerTree.byId(ledgerId);
    if (ledger == null) return null;

    final chain = [...state.ledgerTree.ancestorsOf(ledgerId).reversed, ledger];

    final directSubLedgers = state.ledgerTree
        .childrenOf(ledgerId)
        .where((l) => !l.isArchived)
        .toList(growable: false);

    final targetTxType = ledger.type == LedgerType.income
        ? TransactionType.income
        : TransactionType.expense;

    final directTransactions = state.transactionIndex
        .byLedger(ledgerId)
        .toList(growable: false);
    final descendantTransactions = state.transactionIndex
        .byLedgerSubtree(ledgerId, state.ledgerTree)
        .toList(growable: false);

    var directTotal = 0;
    for (final tx in directTransactions) {
      if (tx.type == targetTxType) {
        directTotal += tx.amountMinor;
      }
    }

    final int rolledUpTotal;
    if (ledger.type == LedgerType.expense) {
      rolledUpTotal = FinancialCalculator.ledgerSpendingMinor(
        ledgerId,
        state.ledgerTree,
        state.transactions,
      );
    } else {
      var sum = 0;
      for (final tx in descendantTransactions) {
        if (tx.type == targetTxType) {
          sum += tx.amountMinor;
        }
      }
      rolledUpTotal = sum;
    }

    final subTotals = <String, int>{};
    for (final child in directSubLedgers) {
      if (child.type == LedgerType.expense) {
        subTotals[child.id] = FinancialCalculator.ledgerSpendingMinor(
          child.id,
          state.ledgerTree,
          state.transactions,
        );
      } else {
        final childTxs = state.transactionIndex.byLedgerSubtree(
          child.id,
          state.ledgerTree,
        );
        var sum = 0;
        for (final tx in childTxs) {
          if (tx.type == targetTxType) sum += tx.amountMinor;
        }
        subTotals[child.id] = sum;
      }
    }

    final activeBudget = state.budgets.cast<Budget?>().firstWhere(
      (b) => b != null && b.isActive && b.ledgerId == ledgerId,
      orElse: () => null,
    );
    final budgetStatus = activeBudget != null
        ? BudgetCalculator.evaluate(
            budget: activeBudget,
            tree: state.ledgerTree,
            transactions: state.transactions,
          )
        : null;

    // Breakdown chart bars (sub-ledgers + direct bucket if > 0)
    final rawBars = <LedgerBreakdownBar>[];
    if (rolledUpTotal > 0) {
      for (final child in directSubLedgers) {
        final val = subTotals[child.id] ?? 0;
        if (val <= 0) continue;
        rawBars.add(
          LedgerBreakdownBar(
            ledgerId: child.id,
            label: child.name,
            amountMinor: val,
            colorValue: child.color,
            sharePercent: ((val * 100) / rolledUpTotal).round(),
          ),
        );
      }
      if (directTotal > 0) {
        rawBars.add(
          LedgerBreakdownBar(
            label: directSubLedgers.isEmpty ? ledger.name : 'Direct',
            amountMinor: directTotal,
            colorValue: ledger.color,
            sharePercent: ((directTotal * 100) / rolledUpTotal).round(),
          ),
        );
      }
      rawBars.sort((a, b) => b.amountMinor.compareTo(a.amountMinor));
    }

    // Monthly trend derived strictly from actual transactions in subtree
    final monthlyBuckets = <String, int>{};
    for (final tx in descendantTransactions) {
      if (tx.type != targetTxType) continue;
      final d = tx.transactionDate.toLocal();
      final key = '${d.year}-${d.month.toString().padLeft(2, '0')}';
      monthlyBuckets[key] = (monthlyBuckets[key] ?? 0) + tx.amountMinor;
    }
    final sortedKeys = monthlyBuckets.keys.toList()..sort();
    final recentKeys = sortedKeys.length > 6
        ? sortedKeys.sublist(sortedKeys.length - 6)
        : sortedKeys;
    final trend = [
      for (final key in recentKeys)
        LedgerMonthlyPoint(
          monthKey: key,
          label: key.substring(2), // YY-MM compact label
          amountMinor: monthlyBuckets[key]!,
        ),
    ];

    return LedgerDetailData(
      ledger: ledger,
      breadcrumbChain: chain,
      directSubLedgers: directSubLedgers,
      subLedgerTotalsMinor: subTotals,
      directTotalMinor: directTotal,
      rolledUpTotalMinor: rolledUpTotal,
      budgetStatus: budgetStatus,
      directTransactions: directTransactions,
      descendantTransactions: descendantTransactions,
      breakdownBars: rawBars,
      monthlyTrend: trend,
    );
  }
}
