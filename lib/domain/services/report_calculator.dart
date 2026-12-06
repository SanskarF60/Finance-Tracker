import 'package:intl/intl.dart';

import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/services/ledger_tree_index.dart';
import 'package:my_expense_book/domain/services/transaction_index.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Consistent inclusive UTC calendar-day date range used across all reports.
class ReportDateRange {
  ReportDateRange({
    required DateTime start,
    required DateTime end,
    required this.label,
  }) : startUtc = DateTime.utc(start.year, start.month, start.day),
       endUtc = DateTime.utc(end.year, end.month, end.day, 23, 59, 59, 999);

  final DateTime startUtc;
  final DateTime endUtc;
  final String label;

  factory ReportDateRange.thisMonth([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toLocal();
    final start = DateTime.utc(ref.year, ref.month, 1);
    final end = DateTime.utc(ref.year, ref.month + 1, 0);
    return ReportDateRange(start: start, end: end, label: 'This Month');
  }

  factory ReportDateRange.lastMonth([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toLocal();
    final start = DateTime.utc(ref.year, ref.month - 1, 1);
    final end = DateTime.utc(ref.year, ref.month, 0);
    return ReportDateRange(start: start, end: end, label: 'Last Month');
  }

  factory ReportDateRange.last3Months([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toLocal();
    final start = DateTime.utc(ref.year, ref.month - 2, 1);
    final end = DateTime.utc(ref.year, ref.month + 1, 0);
    return ReportDateRange(start: start, end: end, label: 'Last 3 Months');
  }

  factory ReportDateRange.thisYear([DateTime? now]) {
    final ref = (now ?? DateTime.now()).toLocal();
    final start = DateTime.utc(ref.year, 1, 1);
    final end = DateTime.utc(ref.year, 12, 31);
    return ReportDateRange(start: start, end: end, label: 'This Year');
  }

  factory ReportDateRange.custom(DateTime start, DateTime end) {
    final fmt = DateFormat.MMMd();
    return ReportDateRange(
      start: start,
      end: end,
      label: '${fmt.format(start)} – ${fmt.format(end)}',
    );
  }

  /// Single consistent date filtering policy across all report calculators.
  bool contains(DateTime date) {
    final utc = date.toUtc();
    return !utc.isBefore(startUtc) && !utc.isAfter(endUtc);
  }

  List<Transaction> filterTransactions(TransactionIndex index) {
    return index.inDateRange(startUtc, endUtc);
  }
}

/// Shared input snapshot passed to every [ReportCalculatorInterface].
class ReportCalculationInput {
  const ReportCalculationInput({
    required this.accounts,
    required this.ledgers,
    required this.ledgerTree,
    required this.transactions,
    required this.transactionIndex,
    required this.budgets,
    required this.contacts,
    required this.dateRange,
    required this.accountBalances,
    this.accountingEntries = const [],
  });

  final List<Account> accounts;
  final List<Ledger> ledgers;
  final LedgerTreeIndex ledgerTree;
  final List<Transaction> transactions;
  final TransactionIndex transactionIndex;
  final List<Budget> budgets;
  final List<Contact> contacts;
  final ReportDateRange dateRange;
  final Map<String, int> accountBalances;
  final List<AccountingEntry> accountingEntries;
}

/// Shared interface for all financial report calculators.
abstract interface class ReportCalculatorInterface<T> {
  T calculate(ReportCalculationInput input);
}

class ReportAccountRow {
  const ReportAccountRow({
    required this.accountId,
    required this.name,
    required this.amountMinor,
    required this.currencyCode,
  });

  final String accountId;
  final String name;
  final int amountMinor;
  final String currencyCode;
}

class BalanceSheetReportData {
  const BalanceSheetReportData({
    required this.assetsMinor,
    required this.liabilitiesMinor,
    required this.netWorthMinor,
    required this.assetRows,
    required this.liabilityRows,
  });

  final int assetsMinor;
  final int liabilitiesMinor;
  final int netWorthMinor;
  final List<ReportAccountRow> assetRows;
  final List<ReportAccountRow> liabilityRows;

  bool get isEmpty => assetRows.isEmpty && liabilityRows.isEmpty;
}

class BalanceSheetReportCalculator
    implements ReportCalculatorInterface<BalanceSheetReportData> {
  const BalanceSheetReportCalculator();

  @override
  BalanceSheetReportData calculate(ReportCalculationInput input) {
    final activeAccounts = input.accounts.where((a) => !a.isArchived).toList();
    var assetsMinor = 0;
    var liabilitiesMinor = 0;
    final assetRows = <ReportAccountRow>[];
    final liabilityRows = <ReportAccountRow>[];

    for (final acc in activeAccounts) {
      final bal = input.accountBalances[acc.id] ?? acc.openingBalanceMinor;
      final isLiabilityType =
          acc.type == AccountType.loan || acc.type == AccountType.card;
      if (isLiabilityType || bal < 0) {
        final liab = bal < 0 ? bal.abs() : bal;
        liabilitiesMinor += liab;
        liabilityRows.add(
          ReportAccountRow(
            accountId: acc.id,
            name: acc.name,
            amountMinor: liab,
            currencyCode: acc.currencyCode,
          ),
        );
      } else {
        assetsMinor += bal;
        assetRows.add(
          ReportAccountRow(
            accountId: acc.id,
            name: acc.name,
            amountMinor: bal,
            currencyCode: acc.currencyCode,
          ),
        );
      }
    }

    return BalanceSheetReportData(
      assetsMinor: assetsMinor,
      liabilitiesMinor: liabilitiesMinor,
      netWorthMinor: assetsMinor - liabilitiesMinor,
      assetRows: List.unmodifiable(assetRows),
      liabilityRows: List.unmodifiable(liabilityRows),
    );
  }
}

class ReportLedgerAmountRow {
  const ReportLedgerAmountRow({
    required this.ledgerId,
    required this.name,
    required this.amountMinor,
    this.sharePercent = 0,
    this.transactions = const [],
  });

  final String ledgerId;
  final String name;
  final int amountMinor;
  final int sharePercent;
  final List<Transaction> transactions;
}

class IncomeExpenseReportData {
  const IncomeExpenseReportData({
    required this.incomeMinor,
    required this.expenseMinor,
    required this.netMinor,
    required this.topExpenseLedgers,
    required this.topIncomeLedgers,
    required this.transactions,
    required this.transactionCount,
  });

  final int incomeMinor;
  final int expenseMinor;
  final int netMinor;
  final List<ReportLedgerAmountRow> topExpenseLedgers;
  final List<ReportLedgerAmountRow> topIncomeLedgers;
  final List<Transaction> transactions;
  final int transactionCount;

  bool get isEmpty => transactionCount == 0;
}

class IncomeExpenseReportCalculator
    implements ReportCalculatorInterface<IncomeExpenseReportData> {
  const IncomeExpenseReportCalculator();

  @override
  IncomeExpenseReportData calculate(ReportCalculationInput input) {
    final rawTxs = input.dateRange.filterTransactions(input.transactionIndex);
    final seenIds = <String>{};
    final includedTxs = <Transaction>[];

    var incomeMinor = 0;
    var expenseMinor = 0;
    final expenseByLedger = <String, List<Transaction>>{};
    final incomeByLedger = <String, List<Transaction>>{};

    for (final tx in rawTxs) {
      if (!seenIds.add(tx.id)) continue;
      if (tx.type == TransactionType.income) {
        incomeMinor += tx.amountMinor;
        includedTxs.add(tx);
        if (tx.ledgerId != null) {
          incomeByLedger.putIfAbsent(tx.ledgerId!, () => []).add(tx);
        }
      } else if (tx.type == TransactionType.expense) {
        expenseMinor += tx.amountMinor;
        includedTxs.add(tx);
        if (tx.ledgerId != null) {
          expenseByLedger.putIfAbsent(tx.ledgerId!, () => []).add(tx);
        }
      }
      // Explicitly excludes transfers, adjustments, and opening balances.
    }

    List<ReportLedgerAmountRow> buildCategoryRows(
      Map<String, List<Transaction>> grouped,
      int total,
    ) {
      final rows = grouped.entries.map((e) {
        final sum = e.value.fold<int>(0, (acc, t) => acc + t.amountMinor);
        final pct = total > 0 ? ((sum * 100) / total).round() : 0;
        return ReportLedgerAmountRow(
          ledgerId: e.key,
          name: input.ledgerTree.byId(e.key)?.name ?? 'Ledger',
          amountMinor: sum,
          sharePercent: pct,
          transactions: List.unmodifiable(e.value),
        );
      }).toList()..sort((a, b) => b.amountMinor.compareTo(a.amountMinor));
      return List.unmodifiable(rows);
    }

    return IncomeExpenseReportData(
      incomeMinor: incomeMinor,
      expenseMinor: expenseMinor,
      netMinor: incomeMinor - expenseMinor,
      topExpenseLedgers: buildCategoryRows(expenseByLedger, expenseMinor),
      topIncomeLedgers: buildCategoryRows(incomeByLedger, incomeMinor),
      transactions: List.unmodifiable(includedTxs),
      transactionCount: includedTxs.length,
    );
  }
}

class LedgerSummaryNode {
  const LedgerSummaryNode({
    required this.ledger,
    required this.directTotalMinor,
    required this.rolledUpTotalMinor,
    required this.directTxCount,
    required this.rolledUpTxCount,
    required this.children,
  });

  final Ledger ledger;
  final int directTotalMinor;
  final int rolledUpTotalMinor;
  final int directTxCount;
  final int rolledUpTxCount;
  final List<LedgerSummaryNode> children;
}

class LedgerSummaryReportData {
  const LedgerSummaryReportData({
    required this.totalIncomeMinor,
    required this.totalExpenseMinor,
    required this.incomeRoots,
    required this.expenseRoots,
    required this.flatSubLedgers,
  });

  final int totalIncomeMinor;
  final int totalExpenseMinor;
  final List<LedgerSummaryNode> incomeRoots;
  final List<LedgerSummaryNode> expenseRoots;
  final List<LedgerSummaryNode> flatSubLedgers;

  bool get isEmpty =>
      totalIncomeMinor == 0 &&
      totalExpenseMinor == 0 &&
      incomeRoots.isEmpty &&
      expenseRoots.isEmpty;
}

class LedgerSummaryReportCalculator
    implements ReportCalculatorInterface<LedgerSummaryReportData> {
  const LedgerSummaryReportCalculator();

  @override
  LedgerSummaryReportData calculate(ReportCalculationInput input) {
    final rawTxs = input.dateRange.filterTransactions(input.transactionIndex);
    final seenIds = <String>{};

    final directByLedger = <String, int>{};
    final directCountByLedger = <String, int>{};
    var totalIncomeMinor = 0;
    var totalExpenseMinor = 0;

    for (final tx in rawTxs) {
      if (!seenIds.add(tx.id)) continue;
      if (tx.type == TransactionType.income) {
        totalIncomeMinor += tx.amountMinor;
      } else if (tx.type == TransactionType.expense) {
        totalExpenseMinor += tx.amountMinor;
      } else {
        continue; // Excludes transfers & adjustments
      }
      if (tx.ledgerId != null) {
        directByLedger[tx.ledgerId!] =
            (directByLedger[tx.ledgerId!] ?? 0) + tx.amountMinor;
        directCountByLedger[tx.ledgerId!] =
            (directCountByLedger[tx.ledgerId!] ?? 0) + 1;
      }
    }

    final allSubNodes = <LedgerSummaryNode>[];

    LedgerSummaryNode buildNode(Ledger ledger) {
      final children = input.ledgerTree
          .childrenOf(ledger.id)
          .where((c) => !c.isArchived)
          .map(buildNode)
          .toList(growable: false);

      final directTotal = directByLedger[ledger.id] ?? 0;
      final directCount = directCountByLedger[ledger.id] ?? 0;

      var rolledUp = directTotal;
      var rolledCount = directCount;
      for (final child in children) {
        rolledUp += child.rolledUpTotalMinor;
        rolledCount += child.rolledUpTxCount;
      }

      final node = LedgerSummaryNode(
        ledger: ledger,
        directTotalMinor: directTotal,
        rolledUpTotalMinor: rolledUp,
        directTxCount: directCount,
        rolledUpTxCount: rolledCount,
        children: List.unmodifiable(children),
      );
      if (ledger.parentId != null) {
        allSubNodes.add(node);
      }
      return node;
    }

    final incomeRoots = input.ledgers
        .where(
          (l) =>
              l.parentId == null &&
              !l.isArchived &&
              l.type == LedgerType.income,
        )
        .map(buildNode)
        .toList(growable: false);
    final expenseRoots = input.ledgers
        .where(
          (l) =>
              l.parentId == null &&
              !l.isArchived &&
              l.type == LedgerType.expense,
        )
        .map(buildNode)
        .toList(growable: false);

    return LedgerSummaryReportData(
      totalIncomeMinor: totalIncomeMinor,
      totalExpenseMinor: totalExpenseMinor,
      incomeRoots: List.unmodifiable(incomeRoots),
      expenseRoots: List.unmodifiable(expenseRoots),
      flatSubLedgers: List.unmodifiable(allSubNodes),
    );
  }
}

class MonthlyComparisonRow {
  const MonthlyComparisonRow({
    required this.label,
    required this.incomeMinor,
    required this.expenseMinor,
    required this.netMinor,
    this.incomeDeltaMinor = 0,
    this.expenseDeltaMinor = 0,
    this.netDeltaMinor = 0,
    this.incomeChangePercent,
    this.expenseChangePercent,
    this.netChangePercent,
  });

  final String label;
  final int incomeMinor;
  final int expenseMinor;
  final int netMinor;
  final int incomeDeltaMinor;
  final int expenseDeltaMinor;
  final int netDeltaMinor;

  /// Null when the previous period value is zero (avoids division by zero).
  final double? incomeChangePercent;

  /// Null when the previous period value is zero (avoids division by zero).
  final double? expenseChangePercent;

  /// Null when the previous period value is zero (avoids division by zero).
  final double? netChangePercent;
}

class CategoryComparisonRow {
  const CategoryComparisonRow({
    required this.ledgerId,
    required this.name,
    required this.currentMinor,
    required this.previousMinor,
    required this.deltaMinor,
    this.changePercent,
  });

  final String ledgerId;
  final String name;
  final int currentMinor;
  final int previousMinor;
  final int deltaMinor;

  /// Null when [previousMinor] is zero.
  final double? changePercent;
}

class MonthlyComparisonReportData {
  const MonthlyComparisonReportData({
    required this.months,
    required this.categoryComparisons,
  });

  final List<MonthlyComparisonRow> months;
  final List<CategoryComparisonRow> categoryComparisons;

  bool get isEmpty =>
      months.every((m) => m.incomeMinor == 0 && m.expenseMinor == 0);
}

class MonthlyComparisonReportCalculator
    implements ReportCalculatorInterface<MonthlyComparisonReportData> {
  const MonthlyComparisonReportCalculator({this.monthCount = 6});

  final int monthCount;

  static double? safePercentChange(int current, int previous) {
    if (previous == 0) return null;
    return ((current - previous) / previous.abs()) * 100.0;
  }

  @override
  MonthlyComparisonReportData calculate(ReportCalculationInput input) {
    final endCal = input.dateRange.endUtc;
    final monthFmt = DateFormat.yMMM();

    final rawMonths = <(String, String, int, int, int)>[];
    for (var offset = 0; offset < monthCount; offset++) {
      final monthDate = DateTime.utc(endCal.year, endCal.month - offset, 1);
      final key =
          '${monthDate.year}-${monthDate.month.toString().padLeft(2, '0')}';
      final txs = input.transactionIndex.byMonthKey(key);
      final inc = FinancialCalculator.totalIncomeMinor(txs);
      final exp = FinancialCalculator.totalExpenseMinor(txs);
      rawMonths.add((key, monthFmt.format(monthDate), inc, exp, inc - exp));
    }

    // rawMonths is newest-first; index i compares against older month i + 1
    final rows = <MonthlyComparisonRow>[];
    for (var i = 0; i < rawMonths.length; i++) {
      final (_, label, inc, exp, net) = rawMonths[i];
      if (i + 1 < rawMonths.length) {
        final (_, _, prevInc, prevExp, prevNet) = rawMonths[i + 1];
        rows.add(
          MonthlyComparisonRow(
            label: label,
            incomeMinor: inc,
            expenseMinor: exp,
            netMinor: net,
            incomeDeltaMinor: inc - prevInc,
            expenseDeltaMinor: exp - prevExp,
            netDeltaMinor: net - prevNet,
            incomeChangePercent: safePercentChange(inc, prevInc),
            expenseChangePercent: safePercentChange(exp, prevExp),
            netChangePercent: safePercentChange(net, prevNet),
          ),
        );
      } else {
        rows.add(
          MonthlyComparisonRow(
            label: label,
            incomeMinor: inc,
            expenseMinor: exp,
            netMinor: net,
          ),
        );
      }
    }

    // Category-level comparison: latest month vs previous month
    final categoryRows = <CategoryComparisonRow>[];
    if (rawMonths.length >= 2) {
      final curKey = rawMonths[0].$1;
      final prevKey = rawMonths[1].$1;

      Map<String, int> expenseByLedger(String key) {
        final map = <String, int>{};
        for (final tx in input.transactionIndex.byMonthKey(key)) {
          if (tx.type == TransactionType.expense && tx.ledgerId != null) {
            map[tx.ledgerId!] = (map[tx.ledgerId!] ?? 0) + tx.amountMinor;
          }
        }
        return map;
      }

      final curMap = expenseByLedger(curKey);
      final prevMap = expenseByLedger(prevKey);
      final allLedgerIds = {...curMap.keys, ...prevMap.keys};

      for (final lid in allLedgerIds) {
        final curVal = curMap[lid] ?? 0;
        final prevVal = prevMap[lid] ?? 0;
        categoryRows.add(
          CategoryComparisonRow(
            ledgerId: lid,
            name: input.ledgerTree.byId(lid)?.name ?? 'Ledger',
            currentMinor: curVal,
            previousMinor: prevVal,
            deltaMinor: curVal - prevVal,
            changePercent: safePercentChange(curVal, prevVal),
          ),
        );
      }
      categoryRows.sort((a, b) => b.currentMinor.compareTo(a.currentMinor));
    }

    return MonthlyComparisonReportData(
      months: List.unmodifiable(rows),
      categoryComparisons: List.unmodifiable(categoryRows),
    );
  }
}

class BudgetVsActualRow {
  const BudgetVsActualRow({
    required this.budgetId,
    required this.ledgerId,
    required this.ledgerName,
    required this.status,
    required this.isSubLedger,
  });

  final String budgetId;
  final String ledgerId;
  final String ledgerName;
  final BudgetStatus status;
  final bool isSubLedger;
}

class UnbudgetedSpendingRow {
  const UnbudgetedSpendingRow({
    required this.ledgerId,
    required this.ledgerName,
    required this.spentMinor,
  });

  final String ledgerId;
  final String ledgerName;
  final int spentMinor;
}

class BudgetVsActualReportData {
  const BudgetVsActualReportData({
    required this.periodType,
    required this.availablePeriodTypes,
    required this.overallBudgetMinor,
    required this.overallSpentMinor,
    required this.overallRemainingMinor,
    required this.overallOverspentMinor,
    required this.overallUtilizationPercent,
    required this.mainLedgerRows,
    required this.subLedgerRows,
    required this.unbudgetedLedgers,
  });

  final BudgetPeriodType periodType;
  final List<BudgetPeriodType> availablePeriodTypes;
  final int overallBudgetMinor;
  final int overallSpentMinor;
  final int overallRemainingMinor;
  final int overallOverspentMinor;
  final int overallUtilizationPercent;
  final List<BudgetVsActualRow> mainLedgerRows;
  final List<BudgetVsActualRow> subLedgerRows;
  final List<UnbudgetedSpendingRow> unbudgetedLedgers;

  bool get isEmpty =>
      mainLedgerRows.isEmpty &&
      subLedgerRows.isEmpty &&
      unbudgetedLedgers.isEmpty;
}

class BudgetVsActualReportCalculator
    implements ReportCalculatorInterface<BudgetVsActualReportData> {
  const BudgetVsActualReportCalculator({
    this.periodType = BudgetPeriodType.monthly,
  });

  final BudgetPeriodType periodType;

  @override
  BudgetVsActualReportData calculate(ReportCalculationInput input) {
    final availableTypes =
        input.budgets.map((b) => b.periodType).toSet().toList()
          ..sort((a, b) => a.index.compareTo(b.index));

    // Only aggregate comparable budget periods (never mix lifetime/custom & monthly)
    final comparableBudgets = input.budgets
        .where((b) => b.periodType == periodType)
        .toList();

    final refDate = input.dateRange.endUtc;
    final mainRows = <BudgetVsActualRow>[];
    final subRows = <BudgetVsActualRow>[];
    final budgetedLedgerIds = <String>{};

    for (final budget in comparableBudgets) {
      final ledger = input.ledgerTree.byId(budget.ledgerId);
      if (ledger == null || ledger.isArchived) continue;
      budgetedLedgerIds.add(ledger.id);

      final status = BudgetCalculator.evaluate(
        budget: budget,
        tree: input.ledgerTree,
        transactions: input.transactions,
        referenceDate: refDate,
      );

      final row = BudgetVsActualRow(
        budgetId: budget.id,
        ledgerId: ledger.id,
        ledgerName: ledger.name,
        status: status,
        isSubLedger: ledger.parentId != null,
      );
      if (row.isSubLedger) {
        subRows.add(row);
      } else {
        mainRows.add(row);
      }
    }

    final overallBudget = BudgetCalculator.overallBudgetTotalMinor(
      comparableBudgets,
      input.ledgerTree,
    );
    final overallSpent = BudgetCalculator.overallBudgetSpentMinor(
      activeBudgets: comparableBudgets,
      tree: input.ledgerTree,
      transactions: input.transactions,
      referenceDate: refDate,
    );
    final overallRemaining = overallBudget > overallSpent
        ? overallBudget - overallSpent
        : 0;
    final overallOverspent = overallSpent > overallBudget
        ? overallSpent - overallBudget
        : 0;
    final overallUtil = overallBudget > 0
        ? ((overallSpent * 100) / overallBudget).round()
        : 0;

    // Unbudgeted spending in the selected dateRange (on active expense ledgers
    // that have no budget in this comparable period)
    final periodTxs = input.dateRange.filterTransactions(
      input.transactionIndex,
    );
    final spentByUnbudgeted = <String, int>{};
    for (final tx in periodTxs) {
      if (tx.type == TransactionType.expense && tx.ledgerId != null) {
        if (!budgetedLedgerIds.contains(tx.ledgerId)) {
          spentByUnbudgeted[tx.ledgerId!] =
              (spentByUnbudgeted[tx.ledgerId!] ?? 0) + tx.amountMinor;
        }
      }
    }
    final unbudgetedRows =
        spentByUnbudgeted.entries
            .map(
              (e) => UnbudgetedSpendingRow(
                ledgerId: e.key,
                ledgerName: input.ledgerTree.byId(e.key)?.name ?? 'Ledger',
                spentMinor: e.value,
              ),
            )
            .toList()
          ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor));

    return BudgetVsActualReportData(
      periodType: periodType,
      availablePeriodTypes: List.unmodifiable(availableTypes),
      overallBudgetMinor: overallBudget,
      overallSpentMinor: overallSpent,
      overallRemainingMinor: overallRemaining,
      overallOverspentMinor: overallOverspent,
      overallUtilizationPercent: overallUtil,
      mainLedgerRows: List.unmodifiable(mainRows),
      subLedgerRows: List.unmodifiable(subRows),
      unbudgetedLedgers: List.unmodifiable(unbudgetedRows),
    );
  }
}

class CashFlowReportData {
  const CashFlowReportData({
    required this.openingCashBalanceMinor,
    required this.inflowsMinor,
    required this.outflowsMinor,
    required this.netCashMovementMinor,
    required this.closingCashBalanceMinor,
    required this.operatingNetMinor,
    required this.investingNetMinor,
    required this.financingNetMinor,
    required this.internalTransferCount,
    required this.liquidAccountCount,
  });

  final int openingCashBalanceMinor;
  final int inflowsMinor;
  final int outflowsMinor;
  final int netCashMovementMinor;
  final int closingCashBalanceMinor;
  final int operatingNetMinor;
  final int investingNetMinor;
  final int financingNetMinor;
  final int internalTransferCount;
  final int liquidAccountCount;

  bool get isReconciled =>
      openingCashBalanceMinor + netCashMovementMinor == closingCashBalanceMinor;

  bool get isEmpty =>
      liquidAccountCount == 0 &&
      inflowsMinor == 0 &&
      outflowsMinor == 0 &&
      internalTransferCount == 0;
}

class CashFlowReportCalculator
    implements ReportCalculatorInterface<CashFlowReportData> {
  const CashFlowReportCalculator();

  static bool _isLiquidType(AccountType type) =>
      type == AccountType.cash ||
      type == AccountType.bank ||
      type == AccountType.wallet;

  @override
  CashFlowReportData calculate(ReportCalculationInput input) {
    final cashAccounts = input.accounts
        .where((a) => !a.isArchived && _isLiquidType(a.type))
        .toList();
    final cashIds = cashAccounts.map((a) => a.id).toSet();
    final accountById = {for (final a in input.accounts) a.id: a};

    var openingBalance = cashAccounts.fold<int>(
      0,
      (sum, a) => sum + a.openingBalanceMinor,
    );

    // Apply all cash-affecting transactions strictly before dateRange.startUtc
    for (final tx in input.transactions) {
      if (!tx.transactionDate.isBefore(input.dateRange.startUtc)) continue;
      final srcCash = cashIds.contains(tx.accountId);
      final destCash =
          tx.destinationAccountId != null &&
          cashIds.contains(tx.destinationAccountId);

      switch (tx.type) {
        case TransactionType.income:
          if (srcCash) openingBalance += tx.amountMinor;
        case TransactionType.expense:
          if (srcCash) openingBalance -= tx.amountMinor;
        case TransactionType.transfer:
          if (destCash && !srcCash) {
            openingBalance += tx.amountMinor;
          } else if (srcCash && !destCash) {
            openingBalance -= tx.amountMinor;
          }
        case TransactionType.adjustment:
          if (srcCash) openingBalance += tx.amountMinor;
      }
    }

    // Identify standalone cash owner-equity entries (paired with assetClearingLedgerId,
    // never non-cash receivable/payable entries).
    final assetClearingKeys = <(DateTime, int, String)>{};
    for (final entry in input.accountingEntries) {
      if (entry.transactionId == null &&
          entry.ledgerId == AccountingEngine.assetClearingLedgerId) {
        assetClearingKeys.add((
          entry.entryDate,
          entry.amountMinor,
          entry.accountId,
        ));
      }
    }

    // Apply cash-affecting owner equity entries strictly before startUtc
    for (final entry in input.accountingEntries) {
      if (entry.transactionId != null ||
          entry.ledgerId != AccountingEngine.ownerEquityLedgerId ||
          !cashIds.contains(entry.accountId) ||
          !entry.entryDate.isBefore(input.dateRange.startUtc) ||
          !assetClearingKeys.contains((
            entry.entryDate,
            entry.amountMinor,
            entry.accountId,
          ))) {
        continue;
      }
      if (entry.direction == AccountingEntryDirection.credit) {
        openingBalance += entry.amountMinor;
      } else {
        openingBalance -= entry.amountMinor;
      }
    }

    // Period cash movements within dateRange
    var inflows = 0;
    var outflows = 0;
    var operatingNet = 0;
    var investingNet = 0;
    var financingNet = 0;
    var internalTransfers = 0;

    final periodTxs = input.dateRange.filterTransactions(
      input.transactionIndex,
    );
    for (final tx in periodTxs) {
      final srcCash = cashIds.contains(tx.accountId);
      final destCash =
          tx.destinationAccountId != null &&
          cashIds.contains(tx.destinationAccountId);

      switch (tx.type) {
        case TransactionType.income:
          if (srcCash) {
            inflows += tx.amountMinor;
            operatingNet += tx.amountMinor;
          }
        case TransactionType.expense:
          if (srcCash) {
            outflows += tx.amountMinor;
            operatingNet -= tx.amountMinor;
          }
        case TransactionType.transfer:
          if (srcCash && destCash) {
            // Excluded from consolidated cash flow
            internalTransfers++;
          } else if (destCash && !srcCash) {
            inflows += tx.amountMinor;
            final srcType = accountById[tx.accountId]?.type;
            if (srcType == AccountType.loan || srcType == AccountType.card) {
              financingNet += tx.amountMinor;
            } else if (srcType == AccountType.other) {
              investingNet += tx.amountMinor;
            } else {
              operatingNet += tx.amountMinor;
            }
          } else if (srcCash && !destCash) {
            outflows += tx.amountMinor;
            final destType = tx.destinationAccountId != null
                ? accountById[tx.destinationAccountId!]?.type
                : null;
            if (destType == AccountType.loan || destType == AccountType.card) {
              financingNet -= tx.amountMinor;
            } else if (destType == AccountType.other) {
              investingNet -= tx.amountMinor;
            } else {
              operatingNet -= tx.amountMinor;
            }
          }
        case TransactionType.adjustment:
          if (srcCash) {
            if (tx.amountMinor > 0) {
              inflows += tx.amountMinor;
              operatingNet += tx.amountMinor;
            } else if (tx.amountMinor < 0) {
              outflows += tx.amountMinor.abs();
              operatingNet += tx.amountMinor;
            }
          }
      }
    }

    // Include explicit cash owner equity entries in dateRange; exclude non-cash
    // entries (e.g. receivables/payables or credit card accruals).
    for (final entry in input.accountingEntries) {
      if (entry.transactionId != null ||
          entry.ledgerId != AccountingEngine.ownerEquityLedgerId ||
          !cashIds.contains(entry.accountId) ||
          !input.dateRange.contains(entry.entryDate) ||
          !assetClearingKeys.contains((
            entry.entryDate,
            entry.amountMinor,
            entry.accountId,
          ))) {
        continue;
      }
      if (entry.direction == AccountingEntryDirection.credit) {
        inflows += entry.amountMinor;
        financingNet += entry.amountMinor;
      } else {
        outflows += entry.amountMinor;
        financingNet -= entry.amountMinor;
      }
    }

    final netCashMovement = inflows - outflows;
    final closingBalance = openingBalance + netCashMovement;

    return CashFlowReportData(
      openingCashBalanceMinor: openingBalance,
      inflowsMinor: inflows,
      outflowsMinor: outflows,
      netCashMovementMinor: netCashMovement,
      closingCashBalanceMinor: closingBalance,
      operatingNetMinor: operatingNet,
      investingNetMinor: investingNet,
      financingNetMinor: financingNet,
      internalTransferCount: internalTransfers,
      liquidAccountCount: cashAccounts.length,
    );
  }
}

class VendorSummaryRow {
  const VendorSummaryRow({
    required this.contact,
    required this.openingOutstandingMinor,
    required this.paymentsMinor,
    required this.receiptsMinor,
    required this.receivablesMinor,
    required this.payablesMinor,
    required this.outstandingBalanceMinor,
    required this.transactions,
  });

  final Contact contact;
  final int openingOutstandingMinor;
  final int paymentsMinor;
  final int receiptsMinor;
  final int receivablesMinor;
  final int payablesMinor;
  final int outstandingBalanceMinor;
  final List<Transaction> transactions;
}

class VendorReportData {
  const VendorReportData({
    required this.vendors,
    required this.totalPaymentsMinor,
    required this.totalReceiptsMinor,
    required this.totalOutstandingMinor,
  });

  final List<VendorSummaryRow> vendors;
  final int totalPaymentsMinor;
  final int totalReceiptsMinor;
  final int totalOutstandingMinor;

  bool get isEmpty => vendors.isEmpty;
}

/// Computes Person/Vendor financial history, payments, receipts, and explicit
/// receivable/payable outstanding balances without inferring debts from ordinary
/// expense history.
class VendorReportCalculator
    implements ReportCalculatorInterface<VendorReportData> {
  const VendorReportCalculator();

  @override
  VendorReportData calculate(ReportCalculationInput input) {
    final periodTxs = input.dateRange.filterTransactions(
      input.transactionIndex,
    );
    final rows = <VendorSummaryRow>[];
    var totalPayments = 0;
    var totalReceipts = 0;
    var totalOutstanding = 0;

    for (final contact in input.contacts) {
      var payments = 0;
      var receipts = 0;
      final contactTxs = <Transaction>[];

      for (final tx in periodTxs) {
        if (tx.contactId != contact.id) continue;
        contactTxs.add(tx);
        if (tx.type == TransactionType.expense) {
          payments += tx.amountMinor;
        } else if (tx.type == TransactionType.income) {
          receipts += tx.amountMinor;
        }
      }

      // Explicit receivables and payables only (never inferred from expenses)
      var openingRec = 0;
      var openingPay = 0;
      var periodRec = 0;
      var periodPay = 0;

      for (final entry in input.accountingEntries) {
        if (entry.contactId != contact.id) continue;
        final isBefore = entry.entryDate.isBefore(input.dateRange.startUtc);
        final inRange = input.dateRange.contains(entry.entryDate);
        if (!isBefore && !inRange) continue;

        if (entry.ledgerId == AccountingEngine.receivableLedgerId) {
          final delta = entry.direction == AccountingEntryDirection.debit
              ? entry.amountMinor
              : -entry.amountMinor;
          if (isBefore) {
            openingRec += delta;
          } else {
            periodRec += delta;
          }
        } else if (entry.ledgerId == AccountingEngine.payableLedgerId) {
          final delta = entry.direction == AccountingEntryDirection.credit
              ? entry.amountMinor
              : -entry.amountMinor;
          if (isBefore) {
            openingPay += delta;
          } else {
            periodPay += delta;
          }
        }
      }

      final openingOutstanding = openingRec - openingPay;
      final outstanding = openingOutstanding + periodRec - periodPay;

      totalPayments += payments;
      totalReceipts += receipts;
      totalOutstanding += outstanding;

      rows.add(
        VendorSummaryRow(
          contact: contact,
          openingOutstandingMinor: openingOutstanding,
          paymentsMinor: payments,
          receiptsMinor: receipts,
          receivablesMinor: periodRec,
          payablesMinor: periodPay,
          outstandingBalanceMinor: outstanding,
          transactions: List.unmodifiable(contactTxs),
        ),
      );
    }

    return VendorReportData(
      vendors: List.unmodifiable(rows),
      totalPaymentsMinor: totalPayments,
      totalReceiptsMinor: totalReceipts,
      totalOutstandingMinor: totalOutstanding,
    );
  }
}
