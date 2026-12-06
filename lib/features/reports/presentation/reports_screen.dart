import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/features/reports/presentation/widgets/report_components.dart';

/// Reports Dashboard (Part 18) providing structured navigation to all
/// financial reports backed by live local data and a consistent date policy.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late ReportDateRange _dateRange;

  @override
  void initState() {
    super.initState();
    _dateRange = ReportDateRange.thisMonth();
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            tooltip: 'Export CSV',
            onPressed: () => context.push('/export-csv'),
            icon: const Icon(Icons.ios_share_rounded),
          ),
          IconButton(
            tooltip: 'Search',
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load reports',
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

          final balanceSheet = const BalanceSheetReportCalculator().calculate(
            input,
          );
          final incomeExpense = const IncomeExpenseReportCalculator().calculate(
            input,
          );
          final cashFlow = const CashFlowReportCalculator().calculate(input);

          final totalBudgetMinor = BudgetCalculator.overallBudgetTotalMinor(
            state.budgets,
            state.ledgerTree,
          );
          final totalBudgetSpentMinor =
              BudgetCalculator.overallBudgetSpentMinor(
                activeBudgets: state.budgets,
                tree: state.ledgerTree,
                transactions: state.transactions,
                referenceDate: _dateRange.endUtc,
              );

          final activeLedgerCount = state.ledgers
              .where((l) => !l.isArchived)
              .length;
          final activeContactCount = state.contacts
              .where((c) => !c.isArchived)
              .length;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Text(
                'Understand where your money goes.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ReportDateRangeSelector(
                selectedRange: _dateRange,
                onChanged: (next) => setState(() => _dateRange = next),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: ReportSummaryCard(
                      label: 'Net Worth',
                      minorUnits: balanceSheet.netWorthMinor,
                      currencyCode: currencyCode,
                      tone: balanceSheet.netWorthMinor >= 0
                          ? AmountTone.income
                          : AmountTone.expense,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: ReportSummaryCard(
                      label: 'Net (${_dateRange.label})',
                      minorUnits: incomeExpense.netMinor,
                      currencyCode: currencyCode,
                      tone: incomeExpense.netMinor >= 0
                          ? AmountTone.income
                          : AmountTone.expense,
                      showSign: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              _ReportCard(
                icon: Icons.account_balance_outlined,
                title: 'Balance Sheet',
                subtitle: 'Assets, liabilities and net worth',
                trailing: AmountDisplay(
                  minorUnits: balanceSheet.netWorthMinor,
                  currencyCode: currencyCode,
                  tone: balanceSheet.netWorthMinor >= 0
                      ? AmountTone.income
                      : AmountTone.expense,
                  size: AmountSize.small,
                ),
                onTap: () => context.push('/reports/balance-sheet'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.swap_vert_rounded,
                title: 'Income & Expenses',
                subtitle: 'Track earnings and spending',
                trailing: AmountDisplay(
                  minorUnits: incomeExpense.netMinor,
                  currencyCode: currencyCode,
                  tone: incomeExpense.netMinor >= 0
                      ? AmountTone.income
                      : AmountTone.expense,
                  size: AmountSize.small,
                  showSign: true,
                ),
                onTap: () => context.push('/reports/income-expenses'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.account_tree_outlined,
                title: 'Ledger Summary',
                subtitle: 'All ledgers and sub-ledgers',
                trailing: AppStatusBadge(label: '$activeLedgerCount ledgers'),
                onTap: () => context.push('/reports/ledger-summary'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.pie_chart_outline_rounded,
                title: 'Budget vs Actual',
                subtitle: 'Planned versus actual spending',
                trailing: totalBudgetMinor > 0
                    ? AmountDisplay(
                        minorUnits: totalBudgetSpentMinor,
                        currencyCode: currencyCode,
                        tone: totalBudgetSpentMinor > totalBudgetMinor
                            ? AmountTone.expense
                            : AmountTone.neutral,
                        size: AmountSize.small,
                      )
                    : const AppStatusBadge(label: 'No budgets'),
                onTap: () => context.push('/reports/budget-vs-actual'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.calendar_view_month_outlined,
                title: 'Monthly Comparison',
                subtitle: 'Compare financial periods',
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/reports/monthly-comparison'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.payments_outlined,
                title: 'Cash Flow',
                subtitle: 'Cash and bank movements',
                trailing: AppStatusBadge(
                  label: '${cashFlow.liquidAccountCount} accounts',
                ),
                onTap: () => context.push('/reports/cash-flow'),
              ),
              const SizedBox(height: AppSpacing.sm),
              _ReportCard(
                icon: Icons.people_outline_rounded,
                title: 'Person / Vendor Ledger',
                subtitle: 'Payments and financial history',
                trailing: AppStatusBadge(label: '$activeContactCount contacts'),
                onTap: () => context.push('/reports/vendor-ledger'),
              ),
              if (kDebugMode) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'All report metrics are computed strictly from local data.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xs,
        ),
        leading: CircleAvatar(
          backgroundColor: colorScheme.primaryContainer,
          foregroundColor: colorScheme.onPrimaryContainer,
          child: Icon(icon),
        ),
        title: Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        trailing: trailing,
        onTap: onTap,
      ),
    );
  }
}
