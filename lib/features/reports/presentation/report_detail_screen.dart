import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/services/accounting_engine.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/accounting/presentation/advanced_accounting_sheet.dart';
import 'package:my_expense_book/features/reports/presentation/widgets/report_components.dart';

enum ReportKind {
  balanceSheet('balance-sheet', 'Balance Sheet'),
  incomeExpenses('income-expenses', 'Income & Expenses'),
  ledgerSummary('ledger-summary', 'Ledger Summary'),
  budgetVsActual('budget-vs-actual', 'Budget vs Actual'),
  monthlyComparison('monthly-comparison', 'Monthly Comparison'),
  cashFlow('cash-flow', 'Cash Flow'),
  vendorLedger('vendor-ledger', 'Person / Vendor Ledger');

  const ReportKind(this.slug, this.title);
  final String slug;
  final String title;

  static ReportKind? tryFromSlug(String slug) {
    for (final k in ReportKind.values) {
      if (k.slug == slug) return k;
    }
    return null;
  }
}

class ReportDetailScreen extends ConsumerStatefulWidget {
  const ReportDetailScreen({required this.reportSlug, super.key});

  final String reportSlug;

  @override
  ConsumerState<ReportDetailScreen> createState() => _ReportDetailScreenState();
}

class _ReportDetailScreenState extends ConsumerState<ReportDetailScreen> {
  late ReportDateRange _dateRange;
  BudgetPeriodType _budgetPeriodType = BudgetPeriodType.monthly;
  DateTime _balanceSheetAsOf = DateTime.now().toUtc();

  @override
  void initState() {
    super.initState();
    _dateRange = ReportDateRange.thisMonth();
  }

  @override
  Widget build(BuildContext context) {
    final kind = ReportKind.tryFromSlug(widget.reportSlug);
    if (kind == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Report')),
        body: ReportEmptyState(
          title: kDebugMode
              ? 'Report Not Implemented (${widget.reportSlug})'
              : 'Report Unavailable',
          description: kDebugMode
              ? 'Development build notice: this report has not been implemented yet. No sample or fake data is shown.'
              : 'This report is not available in the current version.',
        ),
      );
    }

    final financeAsync = ref.watch(financeStateProvider);

    return Scaffold(
      appBar: AppBar(title: Text(kind.title)),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load report',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final currencyCode = state.settings.defaultCurrencyCode;
          final balances = ref.watch(accountBalancesProvider);
          final input = ReportCalculationInput(
            accounts: state.accounts,
            ledgers: state.ledgers,
            ledgerTree: state.ledgerTree,
            transactions: state.transactions,
            transactionIndex: state.transactionIndex,
            budgets: state.budgets,
            contacts: state.contacts,
            dateRange: _dateRange,
            accountBalances: balances,
            accountingEntries: state.accountingEntries,
          );

          return switch (kind) {
            ReportKind.balanceSheet => _BalanceSheetView(
              snapshot: AccountingEngine.computeBalanceSheet(
                accounts: state.accounts,
                transactions: state.transactions,
                accountingEntries: state.accountingEntries,
                asOfDate: _balanceSheetAsOf,
              ),
              asOfDate: _balanceSheetAsOf,
              onPickAsOfDate: (picked) =>
                  setState(() => _balanceSheetAsOf = picked),
              currencyCode: currencyCode,
            ),
            ReportKind.incomeExpenses => _IncomeExpensesView(
              data: const IncomeExpenseReportCalculator().calculate(input),
              dateRange: _dateRange,
              onDateRangeChanged: (next) => setState(() => _dateRange = next),
              currencyCode: currencyCode,
            ),
            ReportKind.ledgerSummary => _LedgerSummaryView(
              state: state,
              data: const LedgerSummaryReportCalculator().calculate(input),
              dateRange: _dateRange,
              onDateRangeChanged: (next) => setState(() => _dateRange = next),
              currencyCode: currencyCode,
            ),
            ReportKind.budgetVsActual => _BudgetVsActualView(
              data: BudgetVsActualReportCalculator(
                periodType: _budgetPeriodType,
              ).calculate(input),
              onPeriodTypeChanged: (next) =>
                  setState(() => _budgetPeriodType = next),
              currencyCode: currencyCode,
            ),
            ReportKind.monthlyComparison => _MonthlyComparisonView(
              data: const MonthlyComparisonReportCalculator().calculate(input),
              dateRange: _dateRange,
              onDateRangeChanged: (next) => setState(() => _dateRange = next),
              currencyCode: currencyCode,
            ),
            ReportKind.cashFlow => _CashFlowView(
              data: const CashFlowReportCalculator().calculate(input),
              dateRange: _dateRange,
              onDateRangeChanged: (next) => setState(() => _dateRange = next),
              currencyCode: currencyCode,
            ),
            ReportKind.vendorLedger => _VendorLedgerView(
              data: const VendorReportCalculator().calculate(input),
              dateRange: _dateRange,
              onDateRangeChanged: (next) => setState(() => _dateRange = next),
              currencyCode: currencyCode,
            ),
          };
        },
      ),
    );
  }
}

class _BalanceSheetView extends StatelessWidget {
  const _BalanceSheetView({
    required this.snapshot,
    required this.asOfDate,
    required this.onPickAsOfDate,
    required this.currencyCode,
  });

  final BalanceSheetSnapshot snapshot;
  final DateTime asOfDate;
  final ValueChanged<DateTime> onPickAsOfDate;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    if (snapshot.isEmpty) {
      return const ReportEmptyState(
        title: 'No active accounts',
        description: 'Add an account to generate your Balance Sheet.',
      );
    }

    final dateFmt = DateFormat.yMMMd();

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          children: [
            Expanded(
              child: ActionChip(
                avatar: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text('As of ${dateFmt.format(asOfDate.toLocal())}'),
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: asOfDate.toLocal(),
                    firstDate: DateTime(2000),
                    lastDate: DateTime(DateTime.now().year + 5),
                  );
                  if (picked != null) {
                    onPickAsOfDate(
                      DateTime.utc(picked.year, picked.month, picked.day),
                    );
                  }
                },
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            FilledButton.tonalIcon(
              onPressed: () => AdvancedAccountingSheet.show(context),
              icon: const Icon(Icons.post_add_rounded, size: 18),
              label: const Text('Accounting Entry'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        FinancialSummaryCard(
          title: 'Equity / Net Worth',
          minorUnits: snapshot.equityMinor,
          currencyCode: currencyCode,
          tone: snapshot.equityMinor >= 0
              ? AmountTone.income
              : AmountTone.expense,
          trailing: AppStatusBadge(
            label: snapshot.isEquationBalanced ? 'Balanced' : 'Out of Balance',
            tone: snapshot.isEquationBalanced
                ? StatusTone.income
                : StatusTone.expense,
          ),
          subtitle: 'Assets = Liabilities + Equity',
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: ReportSummaryCard(
                label: 'Total Assets',
                minorUnits: snapshot.assetsMinor,
                currencyCode: currencyCode,
                tone: AmountTone.income,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: ReportSummaryCard(
                label: 'Total Liabilities',
                minorUnits: snapshot.liabilitiesMinor,
                currencyCode: currencyCode,
                tone: AmountTone.expense,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xl),
        ReportDrillDownList(
          title: 'Assets (${snapshot.assetAccounts.length})',
          items: [
            for (final (acc, bal) in snapshot.assetAccounts)
              ReportDrillDownItem(
                title: acc.name,
                subtitle: acc.type.name.toUpperCase(),
                amountMinor: bal,
                currencyCode: acc.currencyCode,
                tone: AmountTone.income,
                onTap: () => context.push('/accounts/${acc.id}'),
              ),
            if (snapshot.receivablesMinor > 0)
              ReportDrillDownItem(
                title: 'Accounts Receivable',
                subtitle: 'Explicit receivable records',
                amountMinor: snapshot.receivablesMinor,
                currencyCode: currencyCode,
                tone: AmountTone.income,
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.lg),
        ReportDrillDownList(
          title: 'Liabilities (${snapshot.liabilityAccounts.length})',
          items: [
            for (final (acc, liab) in snapshot.liabilityAccounts)
              ReportDrillDownItem(
                title: acc.name,
                subtitle: acc.type.name.toUpperCase(),
                amountMinor: liab,
                currencyCode: acc.currencyCode,
                tone: AmountTone.expense,
                onTap: () => context.push('/accounts/${acc.id}'),
              ),
            if (snapshot.payablesMinor > 0)
              ReportDrillDownItem(
                title: 'Accounts Payable',
                subtitle: 'Explicit payable records',
                amountMinor: snapshot.payablesMinor,
                currencyCode: currencyCode,
                tone: AmountTone.expense,
              ),
          ],
        ),
      ],
    );
  }
}

class _IncomeExpensesView extends StatelessWidget {
  const _IncomeExpensesView({
    required this.data,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.currencyCode,
  });

  final IncomeExpenseReportData data;
  final ReportDateRange dateRange;
  final ValueChanged<ReportDateRange> onDateRangeChanged;
  final String currencyCode;

  Future<void> _showCategoryTransactions(
    BuildContext context,
    ReportLedgerAmountRow row,
    AmountTone tone,
  ) async {
    final dateFmt = DateFormat.yMMMd();
    await AppBottomSheet.show<void>(
      context,
      title: '${row.name} (${row.transactions.length})',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final tx in row.transactions)
            TransactionListTile(
              title: (tx.note != null && tx.note!.trim().isNotEmpty)
                  ? tx.note!.trim()
                  : row.name,
              subtitle: dateFmt.format(tx.transactionDate.toLocal()),
              minorUnits: tx.amountMinor,
              kind: tone == AmountTone.income
                  ? TransactionKind.income
                  : TransactionKind.expense,
              currencyCode: tx.currencyCode,
              onTap: () {
                Navigator.of(context).pop();
                context.push('/activity/${tx.id}');
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxVal = data.incomeMinor > data.expenseMinor
        ? data.incomeMinor
        : data.expenseMinor;
    final barDenom = maxVal > 0 ? maxVal : 1;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        ReportDateRangeSelector(
          selectedRange: dateRange,
          onChanged: onDateRangeChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.isEmpty)
          ReportEmptyState(
            title: 'No activity in ${dateRange.label}',
            description:
                'No income or expense transactions fall within the selected date range.',
            onResetRange: () => onDateRangeChanged(ReportDateRange.thisMonth()),
          )
        else ...[
          FinancialSummaryCard(
            title: 'Net Income (${dateRange.label})',
            minorUnits: data.netMinor,
            currencyCode: currencyCode,
            tone: data.netMinor >= 0 ? AmountTone.income : AmountTone.expense,
            subtitle: 'Excludes opening balances and internal transfers',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: ReportSummaryCard(
                  label: 'Total Income',
                  minorUnits: data.incomeMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.income,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ReportSummaryCard(
                  label: 'Total Expenses',
                  minorUnits: data.expenseMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ReportChartContainer(
            title: 'Income vs Expenses',
            subtitle: dateRange.label,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Income', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: data.incomeMinor / barDenom,
                  minHeight: 10,
                  color: context.semanticColors.income,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text('Expenses', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 4),
                LinearProgressIndicator(
                  value: data.expenseMinor / barDenom,
                  minHeight: 10,
                  color: context.semanticColors.expense,
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.surfaceContainerHighest,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ReportDrillDownList(
            title: 'Expense Category Breakdown',
            emptyText: 'No expenses recorded in this period.',
            items: data.topExpenseLedgers
                .map(
                  (r) => ReportDrillDownItem(
                    title: r.name,
                    subtitle:
                        '${r.sharePercent}% • ${r.transactions.length} tx',
                    amountMinor: r.amountMinor,
                    currencyCode: currencyCode,
                    tone: AmountTone.expense,
                    onTap: () => _showCategoryTransactions(
                      context,
                      r,
                      AmountTone.expense,
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpacing.lg),
          ReportDrillDownList(
            title: 'Income Category Breakdown',
            emptyText: 'No income recorded in this period.',
            items: data.topIncomeLedgers
                .map(
                  (r) => ReportDrillDownItem(
                    title: r.name,
                    subtitle:
                        '${r.sharePercent}% • ${r.transactions.length} tx',
                    amountMinor: r.amountMinor,
                    currencyCode: currencyCode,
                    tone: AmountTone.income,
                    onTap: () => _showCategoryTransactions(
                      context,
                      r,
                      AmountTone.income,
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ],
    );
  }
}

enum _LedgerSummaryViewMode { main, subLedgers }

class _LedgerSummaryView extends StatefulWidget {
  const _LedgerSummaryView({
    required this.state,
    required this.data,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.currencyCode,
  });

  final FinanceState state;
  final LedgerSummaryReportData data;
  final ReportDateRange dateRange;
  final ValueChanged<ReportDateRange> onDateRangeChanged;
  final String currencyCode;

  @override
  State<_LedgerSummaryView> createState() => _LedgerSummaryViewState();
}

class _LedgerSummaryViewState extends State<_LedgerSummaryView> {
  _LedgerSummaryViewMode _mode = _LedgerSummaryViewMode.main;

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final theme = Theme.of(context);

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        ReportDateRangeSelector(
          selectedRange: widget.dateRange,
          onChanged: widget.onDateRangeChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        Row(
          children: [
            Expanded(
              child: ReportSummaryCard(
                label: 'Total Income',
                minorUnits: data.totalIncomeMinor,
                currencyCode: widget.currencyCode,
                tone: AmountTone.income,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: ReportSummaryCard(
                label: 'Total Expenses',
                minorUnits: data.totalExpenseMinor,
                currencyCode: widget.currencyCode,
                tone: AmountTone.expense,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.md),
        AppSegmentedSelector<_LedgerSummaryViewMode>(
          options: const [
            AppSegmentOption(
              value: _LedgerSummaryViewMode.main,
              label: 'Main Ledgers',
            ),
            AppSegmentOption(
              value: _LedgerSummaryViewMode.subLedgers,
              label: 'Sub-Ledgers',
            ),
          ],
          selected: _mode,
          onChanged: (next) => setState(() => _mode = next),
        ),
        const SizedBox(height: AppSpacing.lg),
        if (data.isEmpty)
          ReportEmptyState(
            title: 'No ledger data in ${widget.dateRange.label}',
            description:
                'Add ledgers and transactions to view direct and rolled-up totals.',
            onResetRange: () =>
                widget.onDateRangeChanged(ReportDateRange.thisMonth()),
          )
        else if (_mode == _LedgerSummaryViewMode.main) ...[
          Text(
            'Expense Ledgers',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final node in data.expenseRoots) ...[
            _LedgerTreeTile(
              node: node,
              currencyCode: widget.currencyCode,
              tone: AmountTone.expense,
              depth: 0,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
          const SizedBox(height: AppSpacing.lg),
          Text(
            'Income Ledgers',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          for (final node in data.incomeRoots) ...[
            _LedgerTreeTile(
              node: node,
              currencyCode: widget.currencyCode,
              tone: AmountTone.income,
              depth: 0,
            ),
            const SizedBox(height: AppSpacing.xs),
          ],
        ] else ...[
          if (data.flatSubLedgers.isEmpty)
            const Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text('No sub-ledgers created yet.'),
              ),
            )
          else
            for (final node in data.flatSubLedgers) ...[
              _LedgerSubRowCard(
                node: node,
                parentPath: widget.state.ledgerTree
                    .ancestorsOf(node.ledger.id)
                    .reversed
                    .map((l) => l.name)
                    .join(' > '),
                currencyCode: widget.currencyCode,
                tone: node.ledger.type == LedgerType.income
                    ? AmountTone.income
                    : AmountTone.expense,
              ),
              const SizedBox(height: AppSpacing.xs),
            ],
        ],
      ],
    );
  }
}

class _LedgerTreeTile extends StatelessWidget {
  const _LedgerTreeTile({
    required this.node,
    required this.currencyCode,
    required this.tone,
    required this.depth,
  });

  final LedgerSummaryNode node;
  final String currencyCode;
  final AmountTone tone;
  final int depth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final subtitle = node.children.isEmpty
        ? 'Direct: ${MoneyInputParser.formatEditable(node.directTotalMinor)}'
        : 'Direct: ${MoneyInputParser.formatEditable(node.directTotalMinor)} • Rolled-up: ${MoneyInputParser.formatEditable(node.rolledUpTotalMinor)}';

    if (node.children.isEmpty) {
      return Card(
        margin: EdgeInsets.only(left: depth * AppSpacing.md),
        child: ListTile(
          title: Text(node.ledger.name),
          subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
          trailing: AmountDisplay(
            minorUnits: node.rolledUpTotalMinor,
            currencyCode: currencyCode,
            tone: tone,
            size: AmountSize.small,
          ),
          onTap: () => context.push('/ledgers/${node.ledger.id}'),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.only(left: depth * AppSpacing.md),
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        title: Row(
          children: [
            Expanded(
              child: Text(
                node.ledger.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            AmountDisplay(
              minorUnits: node.rolledUpTotalMinor,
              currencyCode: currencyCode,
              tone: tone,
              size: AmountSize.small,
            ),
          ],
        ),
        subtitle: Text(subtitle, style: theme.textTheme.bodySmall),
        childrenPadding: const EdgeInsets.fromLTRB(
          AppSpacing.sm,
          0,
          AppSpacing.sm,
          AppSpacing.sm,
        ),
        children: [
          for (final child in node.children)
            _LedgerTreeTile(
              node: child,
              currencyCode: currencyCode,
              tone: tone,
              depth: depth + 1,
            ),
        ],
      ),
    );
  }
}

class _LedgerSubRowCard extends StatelessWidget {
  const _LedgerSubRowCard({
    required this.node,
    required this.parentPath,
    required this.currencyCode,
    required this.tone,
  });

  final LedgerSummaryNode node;
  final String parentPath;
  final String currencyCode;
  final AmountTone tone;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: Text(node.ledger.name),
        subtitle: Text(
          '$parentPath • Direct: ${MoneyInputParser.formatEditable(node.directTotalMinor)}',
        ),
        trailing: AmountDisplay(
          minorUnits: node.rolledUpTotalMinor,
          currencyCode: currencyCode,
          tone: tone,
          size: AmountSize.small,
        ),
        onTap: () => context.push('/ledgers/${node.ledger.id}'),
      ),
    );
  }
}

class _MonthlyComparisonView extends StatelessWidget {
  const _MonthlyComparisonView({
    required this.data,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.currencyCode,
  });

  final MonthlyComparisonReportData data;
  final ReportDateRange dateRange;
  final ValueChanged<ReportDateRange> onDateRangeChanged;
  final String currencyCode;

  String _formatPct(double? pct) {
    if (pct == null || pct.isNaN || pct.isInfinite) return '—';
    final sign = pct > 0 ? '+' : '';
    return '$sign${pct.toStringAsFixed(1)}%';
  }

  @override
  Widget build(BuildContext context) {
    final totalIncome = data.months.fold<int>(
      0,
      (sum, m) => sum + m.incomeMinor,
    );
    final totalExpense = data.months.fold<int>(
      0,
      (sum, m) => sum + m.expenseMinor,
    );
    final maxBar = data.months.fold<int>(1, (m, row) {
      final larger = row.incomeMinor > row.expenseMinor
          ? row.incomeMinor
          : row.expenseMinor;
      return larger > m ? larger : m;
    });

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        ReportDateRangeSelector(
          selectedRange: dateRange,
          onChanged: onDateRangeChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.isEmpty)
          const ReportEmptyState(
            title: 'No monthly data yet',
            description:
                'Record income or expenses to compare monthly periods.',
          )
        else ...[
          ReportChartContainer(
            title: '6-Month Income vs Expense',
            subtitle: 'Ending ${data.months.first.label}',
            child: Column(
              children: [
                for (final row in data.months) ...[
                  Row(
                    children: [
                      SizedBox(
                        width: 68,
                        child: Text(
                          row.label,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                      Expanded(
                        child: Column(
                          children: [
                            LinearProgressIndicator(
                              value: row.incomeMinor / maxBar,
                              minHeight: 6,
                              color: context.semanticColors.income,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                            ),
                            const SizedBox(height: 3),
                            LinearProgressIndicator(
                              value: row.expenseMinor / maxBar,
                              minHeight: 6,
                              color: context.semanticColors.expense,
                              backgroundColor: Theme.of(
                                context,
                              ).colorScheme.surfaceContainerHighest,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          ReportFinancialTable(
            headers: const ['Month', 'Income', 'Expense', 'Net', 'MoM %'],
            rows: data.months
                .map(
                  (m) => ReportTableRowData(
                    label: m.label,
                    cells: [
                      MoneyInputParser.formatEditable(m.incomeMinor),
                      MoneyInputParser.formatEditable(m.expenseMinor),
                      MoneyInputParser.formatEditable(m.netMinor),
                      _formatPct(m.netChangePercent),
                    ],
                  ),
                )
                .toList(),
            footerRow: ReportTableRowData(
              label: 'Total',
              cells: [
                MoneyInputParser.formatEditable(totalIncome),
                MoneyInputParser.formatEditable(totalExpense),
                MoneyInputParser.formatEditable(totalIncome - totalExpense),
                '—',
              ],
            ),
          ),
          if (data.categoryComparisons.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Category Comparison (${data.months[0].label} vs ${data.months[1].label})',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: AppSpacing.sm),
            ReportFinancialTable(
              headers: const ['Category', 'Current', 'Previous', 'Change'],
              rows: data.categoryComparisons
                  .map(
                    (c) => ReportTableRowData(
                      label: c.name,
                      cells: [
                        MoneyInputParser.formatEditable(c.currentMinor),
                        MoneyInputParser.formatEditable(c.previousMinor),
                        _formatPct(c.changePercent),
                      ],
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ],
    );
  }
}

enum _BudgetViewMode { main, subLedgers }

class _BudgetVsActualView extends StatefulWidget {
  const _BudgetVsActualView({
    required this.data,
    required this.onPeriodTypeChanged,
    required this.currencyCode,
  });

  final BudgetVsActualReportData data;
  final ValueChanged<BudgetPeriodType> onPeriodTypeChanged;
  final String currencyCode;

  @override
  State<_BudgetVsActualView> createState() => _BudgetVsActualViewState();
}

class _BudgetVsActualViewState extends State<_BudgetVsActualView> {
  _BudgetViewMode _mode = _BudgetViewMode.main;

  String _periodLabel(BudgetPeriodType type) => switch (type) {
    BudgetPeriodType.weekly => 'Weekly',
    BudgetPeriodType.monthly => 'Monthly',
    BudgetPeriodType.quarterly => 'Quarterly',
    BudgetPeriodType.yearly => 'Yearly',
    BudgetPeriodType.custom => 'One-Time / Custom',
  };

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final theme = Theme.of(context);
    final rows = _mode == _BudgetViewMode.main
        ? data.mainLedgerRows
        : data.subLedgerRows;

    final periodOptions = data.availablePeriodTypes.isNotEmpty
        ? data.availablePeriodTypes
        : const [BudgetPeriodType.monthly];

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        SizedBox(
          height: 40,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final pt in periodOptions) ...[
                ChoiceChip(
                  label: Text(_periodLabel(pt)),
                  selected: data.periodType == pt,
                  onSelected: (_) => widget.onPeriodTypeChanged(pt),
                ),
                const SizedBox(width: AppSpacing.xs),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.isEmpty)
          const ReportEmptyState(
            title: 'No budgets in this period type',
            description:
                'Only comparable budget periods are aggregated together. Select another period type or create a budget.',
          )
        else ...[
          ReportChartContainer(
            title: 'Overall ${_periodLabel(data.periodType)} Utilization',
            subtitle:
                '${data.overallUtilizationPercent}% used • Comparable ${_periodLabel(data.periodType).toLowerCase()} budgets only',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: (data.overallUtilizationPercent / 100).clamp(0.0, 1.0),
                  minHeight: 12,
                  color: data.overallOverspentMinor > 0
                      ? context.semanticColors.expense
                      : (data.overallUtilizationPercent >= 80
                            ? context.semanticColors.warning
                            : context.semanticColors.income),
                  backgroundColor: theme.colorScheme.surfaceContainerHighest,
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Expanded(
                      child: ReportSummaryCard(
                        label: 'Allocated',
                        minorUnits: data.overallBudgetMinor,
                        currencyCode: widget.currencyCode,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: ReportSummaryCard(
                        label: 'Actual Spent',
                        minorUnits: data.overallSpentMinor,
                        currencyCode: widget.currencyCode,
                        tone: data.overallOverspentMinor > 0
                            ? AmountTone.expense
                            : AmountTone.neutral,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: ReportSummaryCard(
                        label: data.overallOverspentMinor > 0
                            ? 'Overspent'
                            : 'Remaining',
                        minorUnits: data.overallOverspentMinor > 0
                            ? data.overallOverspentMinor
                            : data.overallRemainingMinor,
                        currencyCode: widget.currencyCode,
                        tone: data.overallOverspentMinor > 0
                            ? AmountTone.expense
                            : AmountTone.income,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSegmentedSelector<_BudgetViewMode>(
            options: const [
              AppSegmentOption(
                value: _BudgetViewMode.main,
                label: 'Main Ledgers',
              ),
              AppSegmentOption(
                value: _BudgetViewMode.subLedgers,
                label: 'Sub-Ledgers',
              ),
            ],
            selected: _mode,
            onChanged: (next) => setState(() => _mode = next),
          ),
          const SizedBox(height: AppSpacing.md),
          if (rows.isEmpty)
            const Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.md),
                child: Text('No budgets in this view.'),
              ),
            )
          else
            for (final row in rows) ...[
              _BudgetRowCard(row: row, currencyCode: widget.currencyCode),
              const SizedBox(height: AppSpacing.sm),
            ],
          if (data.unbudgetedLedgers.isNotEmpty) ...[
            const SizedBox(height: AppSpacing.lg),
            ReportDrillDownList(
              title: 'Unbudgeted Spending',
              items: data.unbudgetedLedgers
                  .map(
                    (u) => ReportDrillDownItem(
                      title: u.ledgerName,
                      subtitle:
                          'No ${_periodLabel(data.periodType).toLowerCase()} budget',
                      amountMinor: u.spentMinor,
                      currencyCode: widget.currencyCode,
                      tone: AmountTone.expense,
                      onTap: () => context.push('/ledgers/${u.ledgerId}'),
                    ),
                  )
                  .toList(),
            ),
          ],
        ],
      ],
    );
  }
}

class _BudgetRowCard extends StatelessWidget {
  const _BudgetRowCard({required this.row, required this.currencyCode});

  final BudgetVsActualRow row;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final s = row.status;
    final statusColor = switch (s.healthState) {
      BudgetHealthState.onTrack => context.semanticColors.income,
      BudgetHealthState.warning => context.semanticColors.warning,
      BudgetHealthState.overspent => context.semanticColors.expense,
    };

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.push('/budgets/${row.budgetId}'),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      row.ledgerName,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  AppStatusBadge(
                    label: '${s.utilizationPercent}%',
                    tone: switch (s.healthState) {
                      BudgetHealthState.onTrack => StatusTone.income,
                      BudgetHealthState.warning => StatusTone.warning,
                      BudgetHealthState.overspent => StatusTone.expense,
                    },
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              LinearProgressIndicator(
                value: (s.utilizationPercent / 100).clamp(0.0, 1.0),
                minHeight: 8,
                color: statusColor,
                backgroundColor: Theme.of(
                  context,
                ).colorScheme.surfaceContainerHighest,
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Budget: ${MoneyInputParser.formatEditable(s.budgetAmountMinor)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    'Spent: ${MoneyInputParser.formatEditable(s.actualSpentMinor)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  Text(
                    s.overspentMinor > 0
                        ? 'Overspent: ${MoneyInputParser.formatEditable(s.overspentMinor)}'
                        : 'Remaining: ${MoneyInputParser.formatEditable(s.remainingMinor)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: statusColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CashFlowView extends StatelessWidget {
  const _CashFlowView({
    required this.data,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.currencyCode,
  });

  final CashFlowReportData data;
  final ReportDateRange dateRange;
  final ValueChanged<ReportDateRange> onDateRangeChanged;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        ReportDateRangeSelector(
          selectedRange: dateRange,
          onChanged: onDateRangeChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.isEmpty)
          ReportEmptyState(
            title: 'No cash flow activity',
            description:
                'No liquid accounts or cash movements in ${dateRange.label}.',
            onResetRange: () => onDateRangeChanged(ReportDateRange.thisMonth()),
          )
        else ...[
          FinancialSummaryCard(
            title: 'Closing Cash & Bank Balance',
            minorUnits: data.closingCashBalanceMinor,
            currencyCode: currencyCode,
            tone: data.closingCashBalanceMinor >= 0
                ? AmountTone.income
                : AmountTone.expense,
            trailing: AppStatusBadge(
              label: data.isReconciled ? 'Reconciled' : 'Check',
              tone: data.isReconciled ? StatusTone.income : StatusTone.warning,
            ),
            subtitle:
                '${data.liquidAccountCount} cash/bank/wallet accounts • Opening + Net = Closing',
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: ReportSummaryCard(
                  label: 'Opening Balance',
                  minorUnits: data.openingCashBalanceMinor,
                  currencyCode: currencyCode,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ReportSummaryCard(
                  label: 'Net Movement',
                  minorUnits: data.netCashMovementMinor,
                  currencyCode: currencyCode,
                  tone: data.netCashMovementMinor >= 0
                      ? AmountTone.income
                      : AmountTone.expense,
                  showSign: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          Row(
            children: [
              Expanded(
                child: ReportSummaryCard(
                  label: 'Cash Inflows',
                  minorUnits: data.inflowsMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.income,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ReportSummaryCard(
                  label: 'Cash Outflows',
                  minorUnits: data.outflowsMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.expense,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          ReportFinancialTable(
            headers: const ['Classification', 'Net Cash'],
            rows: [
              ReportTableRowData(
                label: 'Operating Activities',
                cells: [
                  MoneyInputParser.formatEditable(data.operatingNetMinor),
                ],
              ),
              ReportTableRowData(
                label: 'Investing Activities',
                cells: [
                  MoneyInputParser.formatEditable(data.investingNetMinor),
                ],
              ),
              ReportTableRowData(
                label: 'Financing Activities',
                cells: [
                  MoneyInputParser.formatEditable(data.financingNetMinor),
                ],
              ),
            ],
            footerRow: ReportTableRowData(
              label: 'Net Cash Movement',
              cells: [
                MoneyInputParser.formatEditable(data.netCashMovementMinor),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Internal Cash Transfers Excluded'),
              subtitle: const Text(
                'Transfers between included cash/bank accounts & non-cash entries are excluded',
              ),
              trailing: Text('${data.internalTransferCount}'),
            ),
          ),
        ],
      ],
    );
  }
}

class _VendorLedgerView extends StatelessWidget {
  const _VendorLedgerView({
    required this.data,
    required this.dateRange,
    required this.onDateRangeChanged,
    required this.currencyCode,
  });

  final VendorReportData data;
  final ReportDateRange dateRange;
  final ValueChanged<ReportDateRange> onDateRangeChanged;
  final String currencyCode;

  Future<void> _showVendorTransactions(
    BuildContext context,
    VendorSummaryRow row,
  ) async {
    final dateFmt = DateFormat.yMMMd();
    await AppBottomSheet.show<void>(
      context,
      title: row.contact.name,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (row.transactions.isEmpty)
            const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Text('No transactions in this period.'),
            )
          else
            for (final tx in row.transactions)
              TransactionListTile(
                title: (tx.note != null && tx.note!.trim().isNotEmpty)
                    ? tx.note!.trim()
                    : row.contact.name,
                subtitle: dateFmt.format(tx.transactionDate.toLocal()),
                minorUnits: tx.amountMinor,
                kind: tx.type == TransactionType.income
                    ? TransactionKind.income
                    : (tx.type == TransactionType.expense
                          ? TransactionKind.expense
                          : TransactionKind.transfer),
                currencyCode: tx.currencyCode,
                onTap: () {
                  Navigator.of(context).pop();
                  context.push('/activity/${tx.id}');
                },
              ),
          const SizedBox(height: AppSpacing.sm),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              context.push('/contacts/${row.contact.id}');
            },
            child: const Text('Open Contact Profile'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        ReportDateRangeSelector(
          selectedRange: dateRange,
          onChanged: onDateRangeChanged,
        ),
        const SizedBox(height: AppSpacing.md),
        if (data.isEmpty)
          const ReportEmptyState(
            title: 'No contacts yet',
            description:
                'Add people or vendors to view payments, receipts, and explicit payables or receivables.',
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: ReportSummaryCard(
                  label: 'Total Payments',
                  minorUnits: data.totalPaymentsMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.expense,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: ReportSummaryCard(
                  label: 'Total Receipts',
                  minorUnits: data.totalReceiptsMinor,
                  currencyCode: currencyCode,
                  tone: AmountTone.income,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          for (final row in data.vendors) ...[
            Card(
              margin: EdgeInsets.zero,
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _showVendorTransactions(context, row),
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              row.contact.name,
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          AppStatusBadge(
                            label: '${row.transactions.length} tx',
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Paid: ${MoneyInputParser.formatEditable(row.paymentsMinor)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          Text(
                            'Received: ${MoneyInputParser.formatEditable(row.receiptsMinor)}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                      if (row.openingOutstandingMinor != 0 ||
                          row.receivablesMinor != 0 ||
                          row.payablesMinor != 0 ||
                          row.outstandingBalanceMinor != 0) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'Opening: ${MoneyInputParser.formatEditable(row.openingOutstandingMinor)} • '
                          'Receivable: ${MoneyInputParser.formatEditable(row.receivablesMinor)} • '
                          'Payable: ${MoneyInputParser.formatEditable(row.payablesMinor)} • '
                          'Outstanding: ${MoneyInputParser.formatEditable(row.outstandingBalanceMinor)}',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ],
      ],
    );
  }
}
