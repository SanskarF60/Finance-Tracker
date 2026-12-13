import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_breadcrumbs.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_charts.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/quick_add/presentation/quick_entry_sheet.dart';

/// Unified ledger & project detail screen with rolled-up budgets, sub-ledgers,
/// direct vs descendant transactions, summary, and real-data charts.
class LedgerDetailScreen extends ConsumerStatefulWidget {
  const LedgerDetailScreen({required this.ledgerId, super.key});

  final String ledgerId;

  @override
  ConsumerState<LedgerDetailScreen> createState() => _LedgerDetailScreenState();
}

class _LedgerDetailScreenState extends ConsumerState<LedgerDetailScreen> {
  bool _includeDescendants = true;

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Ledger')),
        body: AppErrorState(
          title: 'Could Not Load Ledger',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        final data = LedgerDetailViewModel.compute(
          state: state,
          ledgerId: widget.ledgerId,
        );

        if (data == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Ledger')),
            body: const AppEmptyState(
              title: 'Ledger Not Found',
              description: 'This ledger may have been deleted.',
            ),
          );
        }

        final ledger = data.ledger;
        final isIncome = ledger.type == LedgerType.income;
        final currencyCode =
            state.activeBook?.currencyCode ??
            state.settings.defaultCurrencyCode;
        final accountMap = {for (final a in state.accounts) a.id: a};

        final visibleTransactions = _includeDescendants
            ? data.descendantTransactions
            : data.directTransactions;

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(ledger.name),
              actions: [
                IconButton(
                  tooltip: 'Edit Ledger',
                  onPressed: () => context.push('/ledgers/edit/${ledger.id}'),
                  icon: const Icon(Icons.edit_outlined),
                ),
              ],
            ),
            body: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.lg,
                    AppSpacing.sm,
                    AppSpacing.lg,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (data.breadcrumbChain.length > 1) ...[
                        LedgerBreadcrumbs(
                          chain: data.breadcrumbChain,
                          onTapLedger: (l) {
                            if (l.id != ledger.id) {
                              context.push('/ledgers/${l.id}');
                            }
                          },
                        ),
                        const SizedBox(height: AppSpacing.sm),
                      ],
                      if (data.budgetStatus != null) ...[
                        Builder(
                          builder: (context) {
                            final status = data.budgetStatus!;
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(AppSpacing.md),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    BudgetProgressBar(
                                      label: 'Budget Utilization',
                                      spentMinor: status.actualSpentMinor,
                                      limitMinor: status.budgetAmountMinor,
                                      currencyCode: currencyCode,
                                    ),
                                    const SizedBox(height: AppSpacing.sm),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          status.overspentMinor > 0
                                              ? 'Overspent'
                                              : 'Remaining',
                                          style: theme.textTheme.bodySmall,
                                        ),
                                        AmountDisplay(
                                          minorUnits: status.overspentMinor > 0
                                              ? status.overspentMinor
                                              : status.remainingMinor,
                                          currencyCode: currencyCode,
                                          size: AmountSize.small,
                                          tone: status.overspentMinor > 0
                                              ? AmountTone.expense
                                              : AmountTone.income,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ] else ...[
                        FinancialSummaryCard(
                          title: isIncome ? 'Total Income' : 'Total Spent',
                          minorUnits: data.rolledUpTotalMinor,
                          currencyCode: currencyCode,
                          tone: isIncome
                              ? AmountTone.income
                              : AmountTone.expense,
                          subtitle: data.directSubLedgers.isEmpty
                              ? null
                              : 'Includes ${data.directSubLedgers.length} sub-categories',
                          trailing: !isIncome
                              ? TextButton(
                                  onPressed: () => context.push(
                                    '/budgets/new?ledgerId=${ledger.id}',
                                  ),
                                  child: const Text('Set Budget'),
                                )
                              : null,
                        ),
                      ],
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          if (ledger.allowChildren && !ledger.isArchived) ...[
                            Expanded(
                              child: AppSecondaryButton(
                                label: 'Add Sub-Category',
                                icon: Icons.create_new_folder_outlined,
                                onPressed: () => context.push(
                                  '/ledgers/new-sub/${ledger.id}',
                                ),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                          ],
                          Expanded(
                            child: AppPrimaryButton(
                              label: isIncome ? 'Add Income' : 'Add Expense',
                              icon: Icons.add_rounded,
                              onPressed: () => QuickEntrySheet.show(
                                context,
                                initialType: isIncome
                                    ? TransactionType.income
                                    : TransactionType.expense,
                                initialLedgerId: ledger.id,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Transactions'),
                    Tab(text: 'Summary'),
                    Tab(text: 'Chart'),
                  ],
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      // 1. Transactions Tab
                      Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.lg,
                              AppSpacing.sm,
                              AppSpacing.lg,
                              AppSpacing.xs,
                            ),
                            child: Row(
                              children: [
                                ChoiceChip(
                                  label: const Text('All Descendants'),
                                  selected: _includeDescendants,
                                  onSelected: (_) => setState(
                                    () => _includeDescendants = true,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                ChoiceChip(
                                  label: const Text('Direct Only'),
                                  selected: !_includeDescendants,
                                  onSelected: (_) => setState(
                                    () => _includeDescendants = false,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(),
                          Expanded(
                            child: visibleTransactions.isEmpty
                                ? AppEmptyState(
                                    icon: Icons.receipt_long_outlined,
                                    title: 'No Transactions',
                                    description: _includeDescendants
                                        ? 'No transactions recorded in this ledger or its sub-ledgers.'
                                        : 'No direct transactions recorded on this ledger.',
                                  )
                                : ListView.separated(
                                    itemCount: visibleTransactions.length,
                                    separatorBuilder: (_, _) => const Divider(),
                                    itemBuilder: (context, index) {
                                      final tx = visibleTransactions[index];
                                      final txLedger = tx.ledgerId != null
                                          ? state.ledgerTree.byId(tx.ledgerId!)
                                          : null;
                                      final acc = accountMap[tx.accountId];
                                      final kind = switch (tx.type) {
                                        TransactionType.income =>
                                          TransactionKind.income,
                                        TransactionType.expense =>
                                          TransactionKind.expense,
                                        TransactionType.transfer =>
                                          TransactionKind.transfer,
                                        TransactionType.adjustment =>
                                          tx.amountMinor >= 0
                                              ? TransactionKind.income
                                              : TransactionKind.expense,
                                      };

                                      return TransactionListTile(
                                        title:
                                            tx.note ??
                                            txLedger?.name ??
                                            'Transaction',
                                        subtitle: [
                                          if (txLedger != null &&
                                              txLedger.id != ledger.id)
                                            txLedger.name,
                                          if (acc != null) acc.name,
                                          DateFormat.yMMMd().format(
                                            tx.transactionDate.toLocal(),
                                          ),
                                        ].join(' • '),
                                        minorUnits: tx.amountMinor,
                                        currencyCode: tx.currencyCode,
                                        kind: kind,
                                        emoji: LedgerIconCatalog.emojiFor(
                                          (txLedger ?? ledger).icon,
                                        ),
                                        onTap: () =>
                                            context.push('/activity/${tx.id}'),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),

                      // 2. Summary Tab (Direct vs Descendant & Direct Sub-Ledgers)
                      ListView(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: FinancialSummaryCard(
                                  title: 'Direct Only',
                                  minorUnits: data.directTotalMinor,
                                  currencyCode: currencyCode,
                                  tone: isIncome
                                      ? AmountTone.income
                                      : AmountTone.expense,
                                ),
                              ),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(
                                child: FinancialSummaryCard(
                                  title: 'All Descendants',
                                  minorUnits: data.rolledUpTotalMinor,
                                  currencyCode: currencyCode,
                                  tone: isIncome
                                      ? AmountTone.income
                                      : AmountTone.expense,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppSpacing.xl),
                          Text(
                            'Direct Sub-Ledgers',
                            style: theme.textTheme.titleMedium,
                          ),
                          const SizedBox(height: AppSpacing.sm),
                          if (data.directSubLedgers.isEmpty)
                            const Card(
                              child: AppEmptyState(
                                icon: Icons.account_tree_outlined,
                                title: 'No Sub-Ledgers',
                                description:
                                    'Add sub-ledgers to break down projects, sites, or tasks.',
                              ),
                            )
                          else
                            Card(
                              clipBehavior: Clip.antiAlias,
                              child: Column(
                                children: [
                                  for (
                                    var i = 0;
                                    i < data.directSubLedgers.length;
                                    i++
                                  ) ...[
                                    if (i > 0) const Divider(),
                                    Builder(
                                      builder: (context) {
                                        final child = data.directSubLedgers[i];
                                        final total =
                                            data.subLedgerTotalsMinor[child
                                                .id] ??
                                            0;
                                        return LedgerListTile(
                                          name: child.name,
                                          minorUnits: total,
                                          currencyCode: currencyCode,
                                          tone: isIncome
                                              ? AmountTone.income
                                              : AmountTone.expense,
                                          icon: LedgerIconCatalog.resolve(
                                            child.icon,
                                          ),
                                          accentColor: Color(child.color),
                                          hasChildren: state.ledgerTree
                                              .childrenOf(child.id)
                                              .isNotEmpty,
                                          onTap: () => context.push(
                                            '/ledgers/${child.id}',
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ],
                              ),
                            ),
                        ],
                      ),

                      // 3. Chart Tab
                      LedgerChartsPanel(
                        breakdownBars: data.breakdownBars,
                        monthlyTrend: data.monthlyTrend,
                        currencyCode: currencyCode,
                        isIncome: isIncome,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
