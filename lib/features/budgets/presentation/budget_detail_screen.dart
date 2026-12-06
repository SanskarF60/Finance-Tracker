import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/budget_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Displays budget metrics (budget, actual spent, remaining, utilization %,
/// overspent amount) and contributing expenses for the resolved period.
class BudgetDetailScreen extends ConsumerWidget {
  const BudgetDetailScreen({required this.budgetId, super.key});

  final String budgetId;

  Future<void> _deleteBudget(
    BuildContext context,
    WidgetRef ref,
    Budget budget,
  ) async {
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Budget?',
      message: 'Deleting a budget does not affect recorded transactions.',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !context.mounted) return;

    final router = GoRouter.of(context);
    await ref.read(financeStateProvider.notifier).deleteBudget(budget.id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (router.canPop()) router.pop();
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final financeAsync = ref.watch(financeStateProvider);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Budget')),
        body: AppErrorState(
          title: 'Error Loading Budget',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        final budget = state.budgets.cast<Budget?>().firstWhere(
          (b) => b?.id == budgetId,
          orElse: () => null,
        );

        if (budget == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Budget')),
            body: const AppEmptyState(
              title: 'Budget Not Found',
              description: 'This budget may have been deleted.',
            ),
          );
        }

        final currencyCode =
            state.activeBook?.currencyCode ??
            state.settings.defaultCurrencyCode;
        final ledger = state.ledgerTree.byId(budget.ledgerId);
        final status = BudgetCalculator.evaluate(
          budget: budget,
          tree: state.ledgerTree,
          transactions: state.transactions,
        );

        final subtree = state.ledgerTree.subtreeIds(budget.ledgerId);
        final periodExpenses = state.transactionIndex.byDateDesc.where((tx) {
          return tx.type == TransactionType.expense &&
              tx.ledgerId != null &&
              subtree.contains(tx.ledgerId) &&
              !tx.transactionDate.isBefore(status.periodRange.startUtc) &&
              !tx.transactionDate.isAfter(status.periodRange.endUtc);
        }).toList();

        return Scaffold(
          appBar: AppBar(
            title: Text(ledger?.name ?? 'Budget'),
            actions: [
              IconButton(
                tooltip: 'Edit Budget',
                onPressed: () => context.push('/budgets/edit/${budget.id}'),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                tooltip: 'Delete Budget',
                onPressed: () => _deleteBudget(context, ref, budget),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      BudgetProgressBar(
                        label: ledger?.name ?? 'Budget',
                        spentMinor: status.actualSpentMinor,
                        limitMinor: status.budgetAmountMinor,
                        currencyCode: currencyCode,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        'Period: ${DateFormat.yMMMd().format(status.periodRange.startUtc.toLocal())} – ${DateFormat.yMMMd().format(status.periodRange.endUtc.toLocal())}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: FinancialSummaryCard(
                      title: 'Actual Spending',
                      minorUnits: status.actualSpentMinor,
                      currencyCode: currencyCode,
                      tone: status.overspentMinor > 0
                          ? AmountTone.expense
                          : AmountTone.neutral,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: status.overspentMinor > 0
                        ? FinancialSummaryCard(
                            title: 'Overspent',
                            minorUnits: status.overspentMinor,
                            currencyCode: currencyCode,
                            tone: AmountTone.expense,
                          )
                        : FinancialSummaryCard(
                            title: 'Remaining',
                            minorUnits: status.remainingMinor,
                            currencyCode: currencyCode,
                            tone: AmountTone.income,
                          ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
              Text(
                'Period Expenses',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: AppSpacing.sm),
              if (periodExpenses.isEmpty)
                const Card(
                  child: AppEmptyState(
                    icon: Icons.receipt_long_outlined,
                    title: 'No Expenses in Period',
                    description:
                        'Expenses recorded under this ledger or its sub-ledgers will appear here.',
                  ),
                )
              else
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (var i = 0; i < periodExpenses.length; i++) ...[
                        if (i > 0) const Divider(),
                        TransactionListTile(
                          title:
                              periodExpenses[i].note ??
                              state.ledgerTree
                                  .byId(periodExpenses[i].ledgerId!)
                                  ?.name ??
                              'Expense',
                          subtitle: DateFormat.yMMMd().format(
                            periodExpenses[i].transactionDate.toLocal(),
                          ),
                          minorUnits: periodExpenses[i].amountMinor,
                          currencyCode: periodExpenses[i].currencyCode,
                          kind: TransactionKind.expense,
                          onTap: () =>
                              context.push('/activity/${periodExpenses[i].id}'),
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
