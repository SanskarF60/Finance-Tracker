import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/recurring_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/home/presentation/home_dashboard_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';
import 'package:my_expense_book/features/settings/presentation/component_showcase_screen.dart';

/// Home Dashboard displaying live derived account balances, period cash flow,
/// quick actions, budget overview, accounts overview, and recent transactions.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late HomePeriodFilter _period = HomePeriodFilter.thisMonth();

  Future<void> _selectPeriod() async {
    final chosen = await AppBottomSheet.show<HomePeriodPreset>(
      context,
      title: 'Select Period',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('This Month'),
            trailing: _period.preset == HomePeriodPreset.thisMonth
                ? Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(HomePeriodPreset.thisMonth),
          ),
          ListTile(
            title: const Text('Last Month'),
            trailing: _period.preset == HomePeriodPreset.lastMonth
                ? Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(HomePeriodPreset.lastMonth),
          ),
          ListTile(
            title: const Text('Last 30 Days'),
            trailing: _period.preset == HomePeriodPreset.last30Days
                ? Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(HomePeriodPreset.last30Days),
          ),
          ListTile(
            title: const Text('Custom Range...'),
            trailing: _period.preset == HomePeriodPreset.custom
                ? Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : null,
            onTap: () => Navigator.of(context).pop(HomePeriodPreset.custom),
          ),
        ],
      ),
    );

    if (chosen == null || !mounted) return;

    if (chosen == HomePeriodPreset.custom) {
      final picked = await showDateRangePicker(
        context: context,
        firstDate: DateTime(1990),
        lastDate: DateTime(DateTime.now().year + 5),
        initialDateRange: DateTimeRange(
          start: _period.startUtc.toLocal(),
          end: _period.endUtc.toLocal(),
        ),
      );
      if (picked != null && mounted) {
        setState(() {
          _period = HomePeriodFilter.custom(picked.start, picked.end);
        });
      }
      return;
    }

    setState(() {
      _period = switch (chosen) {
        HomePeriodPreset.thisMonth => HomePeriodFilter.thisMonth(),
        HomePeriodPreset.lastMonth => HomePeriodFilter.lastMonth(),
        HomePeriodPreset.last30Days => HomePeriodFilter.last30Days(),
        HomePeriodPreset.custom => _period,
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final hideAmounts = ref.watch(hideAmountsProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(financeAsync.asData?.value.activeBook?.name ?? 'Home'),
        actions: [
          IconButton(
            tooltip: 'Search',
            onPressed: () => context.push('/search'),
            icon: const Icon(Icons.search_rounded),
          ),
          IconButton(
            tooltip: hideAmounts ? 'Show amounts' : 'Hide amounts',
            onPressed: () => ref.read(hideAmountsProvider.notifier).toggle(),
            icon: Icon(
              hideAmounts
                  ? Icons.visibility_off_outlined
                  : Icons.visibility_outlined,
            ),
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
        error: (error, _) => AppErrorState(
          title: 'Could Not Load Dashboard',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final currencyCode =
              state.activeBook?.currencyCode ??
              state.settings.defaultCurrencyCode;
          final dashboard = HomeDashboardViewModel.compute(
            state: state,
            period: _period,
          );
          final accountMap = {for (final a in state.accounts) a.id: a};

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              // 1. Total Account Balance (all-time balance across active accounts)
              _TotalBalanceCard(
                totalBalanceMinor: dashboard.totalAccountBalanceMinor,
                currencyCode: currencyCode,
                accountCount: dashboard.activeAccounts.length,
                hideAmounts: hideAmounts,
                onTap: () => context.push('/accounts'),
              ),
              Builder(
                builder: (context) {
                  final today = RecurringCalculator.normalizeCalendarDate(
                    DateTime.now().toLocal(),
                  );
                  var dueCount = 0;
                  for (final rule in state.recurringRules) {
                    dueCount += RecurringCalculator.dueOccurrencesAsOf(
                      rule,
                      asOf: today,
                    ).length;
                  }
                  if (dueCount == 0) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: AppSpacing.md),
                    child: Card(
                      margin: EdgeInsets.zero,
                      color: colorScheme.secondaryContainer,
                      clipBehavior: Clip.antiAlias,
                      child: ListTile(
                        leading: Icon(
                          Icons.event_repeat_rounded,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        title: Text(
                          '$dueCount recurring transaction${dueCount == 1 ? '' : 's'} due',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          'Tap to review and confirm',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                          ),
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: colorScheme.onSecondaryContainer,
                        ),
                        onTap: () => context.push('/recurring'),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.lg),

              // 2. Period Selector & Period Cash Flow (strictly separate from Total Balance)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cash Flow',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  ActionChip(
                    avatar: const Icon(
                      Icons.calendar_today_outlined,
                      size: AppIconSizes.xs,
                    ),
                    label: Text(_period.label),
                    onPressed: _selectPeriod,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  Expanded(
                    child: _MaskedSummaryCard(
                      title: 'Period Income',
                      minorUnits: dashboard.periodIncomeMinor,
                      currencyCode: currencyCode,
                      tone: AmountTone.income,
                      hideAmounts: hideAmounts,
                      icon: Icons.trending_up_rounded,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _MaskedSummaryCard(
                      title: 'Period Expense',
                      minorUnits: dashboard.periodExpenseMinor,
                      currencyCode: currencyCode,
                      tone: AmountTone.expense,
                      hideAmounts: hideAmounts,
                      icon: Icons.trending_down_rounded,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _MaskedSummaryCard(
                title: 'Net Cash Movement (${_period.label})',
                minorUnits: dashboard.netCashMovementMinor,
                currencyCode: currencyCode,
                tone: dashboard.netCashMovementMinor >= 0
                    ? AmountTone.income
                    : AmountTone.expense,
                hideAmounts: hideAmounts,
                subtitle: 'Period income minus expenses (excludes transfers)',
              ),
              const SizedBox(height: AppSpacing.lg),

              // 3. Quick Add Actions
              Row(
                children: [
                  Expanded(
                    child: AppPrimaryButton(
                      label: 'Add Expense',
                      icon: Icons.remove_circle_outline_rounded,
                      onPressed: () => QuickEntrySheet.show(
                        context,
                        initialType: TransactionType.expense,
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: AppSecondaryButton(
                      label: 'Add Income',
                      icon: Icons.add_circle_outline_rounded,
                      onPressed: () => QuickEntrySheet.show(
                        context,
                        initialType: TransactionType.income,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),

              // 4. Budget Overview
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Budget Overview',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push('/budgets'),
                    child: const Text('Manage'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Builder(
                builder: (context) {
                  final activeBudgets = state.budgets
                      .where((b) => b.isActive)
                      .toList();
                  if (activeBudgets.isEmpty) {
                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: AppEmptyState(
                          icon: Icons.pie_chart_outline_rounded,
                          title: 'No Budgets Configured',
                          description:
                              'Set monthly, yearly, or project budgets to track spending.',
                          actionLabel: 'Create Budget',
                          onAction: () => context.push('/budgets/new'),
                        ),
                      ),
                    );
                  }

                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        children: [
                          for (
                            var i = 0;
                            i < activeBudgets.length && i < 3;
                            i++
                          ) ...[
                            if (i > 0) const SizedBox(height: AppSpacing.md),
                            Builder(
                              builder: (context) {
                                final b = activeBudgets[i];
                                final status = BudgetCalculator.evaluate(
                                  budget: b,
                                  tree: state.ledgerTree,
                                  transactions: state.transactions,
                                );
                                final ledgerName =
                                    state.ledgerTree.byId(b.ledgerId)?.name ??
                                    'Budget';
                                return InkWell(
                                  onTap: () => context.push('/budgets/${b.id}'),
                                  child: BudgetProgressBar(
                                    label: ledgerName,
                                    spentMinor: status.actualSpentMinor,
                                    limitMinor: status.budgetAmountMinor,
                                    currencyCode: currencyCode,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: AppSpacing.xl),

              // 5. Accounts Overview
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Accounts Overview',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  TextButton(
                    onPressed: () => context.push('/accounts'),
                    child: const Text('Manage'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              if (dashboard.activeAccounts.isEmpty)
                Card(
                  child: AppEmptyState(
                    icon: Icons.account_balance_wallet_outlined,
                    title: 'No Active Accounts',
                    description: 'Add an account to track balances.',
                    actionLabel: 'Manage Accounts',
                    onAction: () => context.push('/accounts'),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < dashboard.activeAccounts.length;
                        i++
                      ) ...[
                        if (i > 0) const Divider(),
                        Builder(
                          builder: (context) {
                            final acc = dashboard.activeAccounts[i];
                            final bal =
                                dashboard.accountBalances[acc.id] ??
                                acc.openingBalanceMinor;
                            return ListTile(
                              title: Text(acc.name),
                              subtitle: Text(acc.type.displayLabel),
                              trailing: hideAmounts
                                  ? Text(
                                      '••••••',
                                      style: theme.textTheme.bodyLarge
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                            color: colorScheme.onSurfaceVariant,
                                          ),
                                    )
                                  : AmountDisplay(
                                      minorUnits: bal,
                                      currencyCode: acc.currencyCode,
                                      tone: bal < 0
                                          ? AmountTone.expense
                                          : AmountTone.neutral,
                                    ),
                              onTap: () => context.push('/accounts/${acc.id}'),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              const SizedBox(height: AppSpacing.xl),

              // 6. Recent Transactions / New User Empty State
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Recent Transactions',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  if (dashboard.recentTransactions.isNotEmpty)
                    TextButton(
                      onPressed: () => context.go('/activity'),
                      child: const Text('See All'),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              if (dashboard.recentTransactions.isEmpty)
                Card(
                  child: AppEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No Transactions Yet',
                    description:
                        'Log your first expense or income to see live activity.',
                    actionLabel: 'Add First Expense',
                    onAction: () => QuickEntrySheet.show(
                      context,
                      initialType: TransactionType.expense,
                    ),
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (
                        var i = 0;
                        i < dashboard.recentTransactions.length;
                        i++
                      ) ...[
                        if (i > 0) const Divider(),
                        Builder(
                          builder: (context) {
                            final tx = dashboard.recentTransactions[i];
                            final ledger = tx.ledgerId != null
                                ? state.ledgerTree.byId(tx.ledgerId!)
                                : null;
                            final sourceAcc = accountMap[tx.accountId];
                            final kind = switch (tx.type) {
                              TransactionType.income => TransactionKind.income,
                              TransactionType.expense =>
                                TransactionKind.expense,
                              TransactionType.transfer =>
                                TransactionKind.transfer,
                              TransactionType.adjustment =>
                                tx.amountMinor >= 0
                                    ? TransactionKind.income
                                    : TransactionKind.expense,
                            };
                            final subtitle = [
                              if (sourceAcc != null) sourceAcc.name,
                              DateFormat.MMMd().format(
                                tx.transactionDate.toLocal(),
                              ),
                            ].join(' • ');

                            return hideAmounts
                                ? ListTile(
                                    title: Text(
                                      tx.note ??
                                          ledger?.name ??
                                          (tx.type == TransactionType.transfer
                                              ? 'Transfer'
                                              : 'Adjustment'),
                                    ),
                                    subtitle: Text(subtitle),
                                    trailing: const Text('••••••'),
                                    onTap: () =>
                                        context.push('/activity/${tx.id}'),
                                  )
                                : TransactionListTile(
                                    title:
                                        tx.note ??
                                        ledger?.name ??
                                        (tx.type == TransactionType.transfer
                                            ? 'Transfer'
                                            : 'Adjustment'),
                                    subtitle: subtitle,
                                    minorUnits: tx.amountMinor,
                                    currencyCode: tx.currencyCode,
                                    kind: kind,
                                    icon: ledger != null
                                        ? LedgerIconCatalog.resolve(ledger.icon)
                                        : null,
                                    onTap: () =>
                                        context.push('/activity/${tx.id}'),
                                  );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              if (kDebugMode) ...[
                const SizedBox(height: AppSpacing.xl),
                AppSecondaryButton(
                  label: 'Component Showcase (Dev)',
                  icon: Icons.palette_outlined,
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ComponentShowcaseScreen(),
                      ),
                    );
                  },
                ),
              ],
              const SizedBox(height: AppSpacing.lg),
            ],
          );
        },
      ),
    );
  }
}

class _TotalBalanceCard extends StatelessWidget {
  const _TotalBalanceCard({
    required this.totalBalanceMinor,
    required this.currencyCode,
    required this.accountCount,
    required this.hideAmounts,
    required this.onTap,
  });

  final int totalBalanceMinor;
  final String currencyCode;
  final int accountCount;
  final bool hideAmounts;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Total Account Balance',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    size: AppIconSizes.md,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              if (hideAmounts)
                Text(
                  '••••••',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                )
              else
                AmountDisplay(
                  minorUnits: totalBalanceMinor,
                  currencyCode: currencyCode,
                  tone: totalBalanceMinor < 0
                      ? AmountTone.expense
                      : AmountTone.neutral,
                  size: AmountSize.hero,
                ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Across $accountCount active ${accountCount == 1 ? 'account' : 'accounts'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MaskedSummaryCard extends StatelessWidget {
  const _MaskedSummaryCard({
    required this.title,
    required this.minorUnits,
    required this.currencyCode,
    required this.tone,
    required this.hideAmounts,
    this.subtitle,
    this.icon,
  });

  final String title;
  final int minorUnits;
  final String currencyCode;
  final AmountTone tone;
  final bool hideAmounts;
  final String? subtitle;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (!hideAmounts) {
      return FinancialSummaryCard(
        title: title,
        minorUnits: minorUnits,
        currencyCode: currencyCode,
        tone: tone,
        subtitle: subtitle,
        icon: icon,
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              title,
              style: theme.textTheme.labelLarge?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '••••••',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
