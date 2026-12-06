import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

enum BudgetHealthState { onTrack, warning, overspent }

class BudgetPeriodRange {
  const BudgetPeriodRange({required this.startUtc, required this.endUtc});

  final DateTime startUtc;
  final DateTime endUtc;
}

class BudgetStatus {
  const BudgetStatus({
    required this.budget,
    required this.periodRange,
    required this.budgetAmountMinor,
    required this.actualSpentMinor,
    required this.remainingMinor,
    required this.overspentMinor,
    required this.utilizationPercent,
    required this.healthState,
  });

  final Budget budget;
  final BudgetPeriodRange periodRange;
  final int budgetAmountMinor;
  final int actualSpentMinor;
  final int remainingMinor;
  final int overspentMinor;
  final int utilizationPercent;
  final BudgetHealthState healthState;
}

class ChildAllocationWarning {
  const ChildAllocationWarning({
    required this.parentBudgetMinor,
    required this.childrenTotalMinor,
  });

  final int parentBudgetMinor;
  final int childrenTotalMinor;
}

/// Pure Dart budget period resolution, rollup, and anti-double-counting engine.
abstract final class BudgetCalculator {
  static const int defaultWarningThresholdPercent = 80;

  static int daysInMonth(int year, int month) {
    return DateTime.utc(year, month + 1, 0).day;
  }

  /// Resolves the active [BudgetPeriodRange] for [budget] at [referenceDate].
  static BudgetPeriodRange resolvePeriodRange(
    Budget budget, {
    DateTime? referenceDate,
  }) {
    final ref = (referenceDate ?? DateTime.now()).toUtc();

    switch (budget.periodType) {
      case BudgetPeriodType.monthly:
        final cycleDay = (budget.cycleStartDay ?? 1).clamp(1, 31);
        if (cycleDay == 1) {
          final start = DateTime.utc(ref.year, ref.month, 1);
          final lastDay = daysInMonth(ref.year, ref.month);
          final end = DateTime.utc(
            ref.year,
            ref.month,
            lastDay,
            23,
            59,
            59,
            999,
            999,
          );
          return BudgetPeriodRange(startUtc: start, endUtc: end);
        }

        final currentMonthStartDay = cycleDay.clamp(
          1,
          daysInMonth(ref.year, ref.month),
        );
        final int startYear;
        final int startMonth;
        if (ref.day >= currentMonthStartDay) {
          startYear = ref.year;
          startMonth = ref.month;
        } else if (ref.month == 1) {
          startYear = ref.year - 1;
          startMonth = 12;
        } else {
          startYear = ref.year;
          startMonth = ref.month - 1;
        }

        final clampedStartDay = cycleDay.clamp(
          1,
          daysInMonth(startYear, startMonth),
        );
        final start = DateTime.utc(startYear, startMonth, clampedStartDay);

        final nextYear = startMonth == 12 ? startYear + 1 : startYear;
        final nextMonth = startMonth == 12 ? 1 : startMonth + 1;
        final clampedNextDay = cycleDay.clamp(
          1,
          daysInMonth(nextYear, nextMonth),
        );
        final nextStart = DateTime.utc(nextYear, nextMonth, clampedNextDay);
        final end = nextStart.subtract(const Duration(microseconds: 1));
        return BudgetPeriodRange(startUtc: start, endUtc: end);

      case BudgetPeriodType.yearly:
        final start = DateTime.utc(ref.year, 1, 1);
        final end = DateTime.utc(ref.year, 12, 31, 23, 59, 59, 999, 999);
        return BudgetPeriodRange(startUtc: start, endUtc: end);

      case BudgetPeriodType.weekly:
        final dayStart = DateTime.utc(ref.year, ref.month, ref.day);
        final weekStart = dayStart.subtract(
          Duration(days: ref.weekday - DateTime.monday),
        );
        final weekEnd = weekStart
            .add(const Duration(days: 7))
            .subtract(const Duration(microseconds: 1));
        return BudgetPeriodRange(startUtc: weekStart, endUtc: weekEnd);

      case BudgetPeriodType.quarterly:
        final quarterStartMonth = ((ref.month - 1) ~/ 3) * 3 + 1;
        final start = DateTime.utc(ref.year, quarterStartMonth, 1);
        final endMonth = quarterStartMonth + 2;
        final end = DateTime.utc(
          ref.year,
          endMonth,
          daysInMonth(ref.year, endMonth),
          23,
          59,
          59,
          999,
          999,
        );
        return BudgetPeriodRange(startUtc: start, endUtc: end);

      case BudgetPeriodType.custom:
        final s = DateTime.utc(
          budget.startDate.year,
          budget.startDate.month,
          budget.startDate.day,
        );
        final e = DateTime.utc(
          budget.endDate.year,
          budget.endDate.month,
          budget.endDate.day,
          23,
          59,
          59,
          999,
          999,
        );
        return BudgetPeriodRange(startUtc: s, endUtc: e);
    }
  }

  /// Resolves the nearest active ancestor budget for [ledgerId], if any,
  /// enabling period inheritance from parent ledgers.
  static Budget? findAncestorBudget({
    required String ledgerId,
    required List<Budget> activeBudgets,
    required LedgerTreeIndex tree,
  }) {
    final byLedger = {for (final b in activeBudgets) b.ledgerId: b};
    for (final ancestor in tree.ancestorsOf(ledgerId)) {
      final parentBudget = byLedger[ancestor.id];
      if (parentBudget != null) return parentBudget;
    }
    return null;
  }

  /// Computes [BudgetStatus] for [budget] using rolled-up nested ledger
  /// expenses within its resolved period.
  static BudgetStatus evaluate({
    required Budget budget,
    required LedgerTreeIndex tree,
    required Iterable<Transaction> transactions,
    DateTime? referenceDate,
    int warningThresholdPercent = defaultWarningThresholdPercent,
  }) {
    final range = resolvePeriodRange(budget, referenceDate: referenceDate);
    final spent = FinancialCalculator.ledgerSpendingMinor(
      budget.ledgerId,
      tree,
      transactions,
      start: range.startUtc,
      end: range.endUtc,
    );

    final limit = budget.amountMinor;
    final remaining = limit > spent ? limit - spent : 0;
    final overspent = spent > limit ? spent - limit : 0;

    final int percent;
    if (limit <= 0) {
      percent = spent > 0 ? 100 : 0;
    } else {
      percent = ((spent * 100) / limit).round();
    }

    final BudgetHealthState health;
    if (spent > limit) {
      health = BudgetHealthState.overspent;
    } else if (percent >= warningThresholdPercent) {
      health = BudgetHealthState.warning;
    } else {
      health = BudgetHealthState.onTrack;
    }

    return BudgetStatus(
      budget: budget,
      periodRange: range,
      budgetAmountMinor: limit,
      actualSpentMinor: spent,
      remainingMinor: remaining,
      overspentMinor: overspent,
      utilizationPercent: percent,
      healthState: health,
    );
  }

  /// Returns top-level budgeted roots so parent and descendant budgets are
  /// never double-counted in overall budget totals.
  static List<Budget> topLevelBudgetRoots(
    List<Budget> activeBudgets,
    LedgerTreeIndex tree,
  ) {
    final budgetedLedgerIds = {for (final b in activeBudgets) b.ledgerId};
    return activeBudgets
        .where((b) {
          for (final ancestor in tree.ancestorsOf(b.ledgerId)) {
            if (budgetedLedgerIds.contains(ancestor.id)) {
              return false;
            }
          }
          return true;
        })
        .toList(growable: false);
  }

  /// Sums overall allocated budget across [topLevelBudgetRoots] without
  /// double-counting parent and child budgets.
  static int overallBudgetTotalMinor(
    List<Budget> activeBudgets,
    LedgerTreeIndex tree,
  ) {
    var total = 0;
    for (final b in topLevelBudgetRoots(activeBudgets, tree)) {
      total += b.amountMinor;
    }
    return total;
  }

  /// Sums deduplicated spending across all [topLevelBudgetRoots].
  static int overallBudgetSpentMinor({
    required List<Budget> activeBudgets,
    required LedgerTreeIndex tree,
    required Iterable<Transaction> transactions,
    DateTime? referenceDate,
  }) {
    final roots = topLevelBudgetRoots(activeBudgets, tree);
    var total = 0;
    for (final b in roots) {
      final range = resolvePeriodRange(b, referenceDate: referenceDate);
      total += FinancialCalculator.ledgerSpendingMinor(
        b.ledgerId,
        tree,
        transactions,
        start: range.startUtc,
        end: range.endUtc,
      );
    }
    return total;
  }

  /// Checks whether comparable child budgets (same [BudgetPeriodType]) under
  /// [parentLedgerId] exceed the parent budget allocation.
  static ChildAllocationWarning? checkChildAllocationExceedsParent({
    required String parentLedgerId,
    required List<Budget> activeBudgets,
    required LedgerTreeIndex tree,
  }) {
    final byLedger = {for (final b in activeBudgets) b.ledgerId: b};
    final parentBudget = byLedger[parentLedgerId];
    if (parentBudget == null) return null;

    final directChildren = tree.childrenOf(parentLedgerId);
    var childrenTotal = 0;
    for (final child in directChildren) {
      final childBudget = byLedger[child.id];
      if (childBudget != null &&
          childBudget.periodType == parentBudget.periodType) {
        childrenTotal += childBudget.amountMinor;
      }
    }

    if (childrenTotal > parentBudget.amountMinor) {
      return ChildAllocationWarning(
        parentBudgetMinor: parentBudget.amountMinor,
        childrenTotalMinor: childrenTotal,
      );
    }
    return null;
  }

  /// Returns active expense ledgers that have no active budget assigned.
  static List<Ledger> unbudgetedExpenseLedgers({
    required List<Ledger> ledgers,
    required List<Budget> activeBudgets,
  }) {
    final budgetedIds = {for (final b in activeBudgets) b.ledgerId};
    return ledgers
        .where(
          (l) =>
              !l.isArchived &&
              l.type == LedgerType.expense &&
              !budgetedIds.contains(l.id),
        )
        .toList(growable: false);
  }
}
