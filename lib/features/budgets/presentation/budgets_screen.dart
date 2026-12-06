import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';

/// Budget overview screen displaying overall non-double-counted budget totals,
/// per-ledger budgets, and unbudgeted expense ledgers.
class BudgetsScreen extends ConsumerWidget {
  const BudgetsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Budgets'),
        actions: [
          IconButton(
            tooltip: 'Add Budget',
            onPressed: () => context.push('/budgets/new'),
            icon: const Icon(Icons.add_rounded),
          ),
        ],
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorState(
          title: 'Could Not Load Budgets',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final currencyCode =
              state.activeBook?.currencyCode ??
              state.settings.defaultCurrencyCode;
          final activeBudgets = state.budgets.where((b) => b.isActive).toList();
          final unbudgeted = BudgetCalculator.unbudgetedExpenseLedgers(
            ledgers: state.ledgers,
            activeBudgets: activeBudgets,
          );

          if (activeBudgets.isEmpty && unbudgeted.isEmpty) {
            return AppEmptyState(
              icon: Icons.pie_chart_outline_rounded,
              title: 'No Budgets Yet',
              description:
                  'Create monthly, yearly, or project budgets to track spending.',
              actionLabel: 'Create Budget',
              onAction: () => context.push('/budgets/new'),
            );
          }

          final overallAllocated = BudgetCalculator.overallBudgetTotalMinor(
            activeBudgets,
            state.ledgerTree,
          );
          final overallSpent = BudgetCalculator.overallBudgetSpentMinor(
            activeBudgets: activeBudgets,
            tree: state.ledgerTree,
            transactions: state.transactions,
          );

          final statuses = activeBudgets
              .map(
                (b) => BudgetCalculator.evaluate(
                  budget: b,
                  tree: state.ledgerTree,
                  transactions: state.transactions,
                ),
              )
              .toList();

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              if (activeBudgets.isEmpty)
                Card(
                  child: AppEmptyState(
                    icon: Icons.pie_chart_outline_rounded,
                    title: 'No Active Budgets',
                    description: 'Set spending limits on your expense ledgers.',
                    actionLabel: 'Create Budget',
                    onAction: () => context.push('/budgets/new'),
                  ),
                )
              else ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: BudgetProgressBar(
                      label: 'Overall Budgeted Spending',
                      spentMinor: overallSpent,
                      limitMinor: overallAllocated,
                      currencyCode: currencyCode,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.xl),
                Text('Active Budgets', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                for (final status in statuses) ...[
                  Builder(
                    builder: (context) {
                      final ledger = state.ledgerTree.byId(
                        status.budget.ledgerId,
                      );
                      final name = ledger?.name ?? 'Ledger';

                      return Card(
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          onTap: () =>
                              context.push('/budgets/${status.budget.id}'),
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                BudgetProgressBar(
                                  label: name,
                                  spentMinor: status.actualSpentMinor,
                                  limitMinor: status.budgetAmountMinor,
                                  currencyCode: currencyCode,
                                ),
                                if (status.overspentMinor > 0) ...[
                                  const SizedBox(height: AppSpacing.xs),
                                  Row(
                                    children: [
                                      Text(
                                        'Overspent by ',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: context
                                                  .semanticColors
                                                  .expense,
                                            ),
                                      ),
                                      AmountDisplay(
                                        minorUnits: status.overspentMinor,
                                        currencyCode: currencyCode,
                                        tone: AmountTone.expense,
                                        size: AmountSize.small,
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
              ],
              if (unbudgeted.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.lg),
                Text('Unbudgeted Ledgers', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < unbudgeted.length; i++) ...[
                        if (i > 0) const Divider(),
                        Builder(
                          builder: (context) {
                            final ledger = unbudgeted[i];
                            final spent =
                                FinancialCalculator.ledgerSpendingMinor(
                                  ledger.id,
                                  state.ledgerTree,
                                  state.transactions,
                                );
                            return ListTile(
                              title: Text(ledger.name),
                              subtitle: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text('Spent: '),
                                  AmountDisplay(
                                    minorUnits: spent,
                                    currencyCode: currencyCode,
                                    size: AmountSize.small,
                                  ),
                                ],
                              ),
                              trailing: TextButton(
                                onPressed: () => context.push(
                                  '/budgets/new?ledgerId=${ledger.id}',
                                ),
                                child: const Text('Set Budget'),
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
