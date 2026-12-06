import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';

enum HomePeriodPreset { thisMonth, lastMonth, last30Days, custom }

class HomePeriodFilter {
  const HomePeriodFilter({
    required this.preset,
    required this.startUtc,
    required this.endUtc,
    required this.label,
  });

  final HomePeriodPreset preset;
  final DateTime startUtc;
  final DateTime endUtc;
  final String label;

  factory HomePeriodFilter.thisMonth([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toUtc();
    final start = DateTime.utc(ref.year, ref.month, 1);
    final nextMonth = ref.month == 12
        ? DateTime.utc(ref.year + 1, 1, 1)
        : DateTime.utc(ref.year, ref.month + 1, 1);
    final end = nextMonth.subtract(const Duration(microseconds: 1));
    return HomePeriodFilter(
      preset: HomePeriodPreset.thisMonth,
      startUtc: start,
      endUtc: end,
      label: DateFormat.yMMM().format(start),
    );
  }

  factory HomePeriodFilter.lastMonth([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toUtc();
    final start = ref.month == 1
        ? DateTime.utc(ref.year - 1, 12, 1)
        : DateTime.utc(ref.year, ref.month - 1, 1);
    final end = DateTime.utc(
      ref.year,
      ref.month,
      1,
    ).subtract(const Duration(microseconds: 1));
    return HomePeriodFilter(
      preset: HomePeriodPreset.lastMonth,
      startUtc: start,
      endUtc: end,
      label: DateFormat.yMMM().format(start),
    );
  }

  factory HomePeriodFilter.last30Days([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toUtc();
    final end = DateTime.utc(ref.year, ref.month, ref.day, 23, 59, 59, 999);
    final start = DateTime.utc(
      ref.year,
      ref.month,
      ref.day,
    ).subtract(const Duration(days: 29));
    return HomePeriodFilter(
      preset: HomePeriodPreset.last30Days,
      startUtc: start,
      endUtc: end,
      label: 'Last 30 Days',
    );
  }

  factory HomePeriodFilter.custom(DateTime start, DateTime end) {
    final s = DateTime.utc(start.year, start.month, start.day);
    final e = DateTime.utc(end.year, end.month, end.day, 23, 59, 59, 999);
    final label =
        '${DateFormat.MMMd().format(s.toLocal())} – ${DateFormat.MMMd().format(e.toLocal())}';
    return HomePeriodFilter(
      preset: HomePeriodPreset.custom,
      startUtc: s,
      endUtc: e,
      label: label,
    );
  }
}

class HomeDashboardData {
  const HomeDashboardData({
    required this.totalAccountBalanceMinor,
    required this.periodIncomeMinor,
    required this.periodExpenseMinor,
    required this.netCashMovementMinor,
    required this.activeAccounts,
    required this.accountBalances,
    required this.recentTransactions,
  });

  /// Current balance across all active accounts (includes opening balances,
  /// all-time transactions, and transfers). Distinct from period cash flow.
  final int totalAccountBalanceMinor;

  /// Income recorded strictly within the selected period.
  final int periodIncomeMinor;

  /// Expenses recorded strictly within the selected period.
  final int periodExpenseMinor;

  /// Period income minus period expenses (excludes transfers & opening balances).
  final int netCashMovementMinor;

  final List<Account> activeAccounts;
  final Map<String, int> accountBalances;
  final List<Transaction> recentTransactions;
}

abstract final class HomeDashboardViewModel {
  static HomeDashboardData compute({
    required FinanceState state,
    required HomePeriodFilter period,
    int recentLimit = 5,
  }) {
    final activeAccounts = state.accounts
        .where((a) => !a.isArchived)
        .toList(growable: false);
    final balances = FinancialCalculator.allAccountBalancesMinor(
      activeAccounts,
      state.transactions,
    );

    var totalAccountBalance = 0;
    for (final acc in activeAccounts) {
      totalAccountBalance += balances[acc.id] ?? acc.openingBalanceMinor;
    }

    final periodIncome = FinancialCalculator.totalIncomeMinor(
      state.transactions,
      start: period.startUtc,
      end: period.endUtc,
    );
    final periodExpense = FinancialCalculator.totalExpenseMinor(
      state.transactions,
      start: period.startUtc,
      end: period.endUtc,
    );

    return HomeDashboardData(
      totalAccountBalanceMinor: totalAccountBalance,
      periodIncomeMinor: periodIncome,
      periodExpenseMinor: periodExpense,
      netCashMovementMinor: periodIncome - periodExpense,
      activeAccounts: activeAccounts,
      accountBalances: balances,
      recentTransactions: state.transactionIndex.byDateDesc
          .take(recentLimit)
          .toList(),
    );
  }
}

class HideAmountsNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() => state = !state;
}

final hideAmountsProvider = NotifierProvider<HideAmountsNotifier, bool>(
  HideAmountsNotifier.new,
);
