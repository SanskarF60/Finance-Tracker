import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/services/financial_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_tree_view_model.dart';

enum _LedgerViewMode { tree, flat }

/// Hierarchical and flat ledger management screen.
class LedgersScreen extends ConsumerStatefulWidget {
  const LedgersScreen({super.key});

  @override
  ConsumerState<LedgersScreen> createState() => _LedgersScreenState();
}

class _LedgersScreenState extends ConsumerState<LedgersScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _expandedIds = {};

  _LedgerViewMode _viewMode = _LedgerViewMode.tree;
  LedgerType _typeFilter = LedgerType.expense;
  bool _showArchived = false;
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _expandAll(List<Ledger> ledgers) {
    setState(() {
      _expandedIds.addAll(ledgers.map((l) => l.id));
    });
  }

  void _collapseAll() {
    setState(_expandedIds.clear);
  }

  int _rolledUpAmountMinor(FinanceState state, Ledger ledger) {
    if (ledger.type == LedgerType.expense) {
      return FinancialCalculator.ledgerSpendingMinor(
        ledger.id,
        state.ledgerTree,
        state.transactions,
      );
    }
    if (ledger.type == LedgerType.income) {
      final subtree = state.ledgerTree.subtreeIds(ledger.id);
      var total = 0;
      for (final tx in state.transactions) {
        if (tx.type == TransactionType.income &&
            tx.ledgerId != null &&
            subtree.contains(tx.ledgerId)) {
          total += tx.amountMinor;
        }
      }
      return total;
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Ledgers'),
        actions: [
          IconButton(
            tooltip: _viewMode == _LedgerViewMode.tree
                ? 'Switch to Flat View'
                : 'Switch to Tree View',
            onPressed: () {
              setState(() {
                _viewMode = _viewMode == _LedgerViewMode.tree
                    ? _LedgerViewMode.flat
                    : _LedgerViewMode.tree;
              });
            },
            icon: Icon(
              _viewMode == _LedgerViewMode.tree
                  ? Icons.view_list_rounded
                  : Icons.account_tree_outlined,
            ),
          ),
          IconButton(
            tooltip: 'Add Main Ledger',
            onPressed: () =>
                context.push('/ledgers/new?type=${_typeFilter.name}'),
            icon: const Icon(Icons.add_rounded),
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
          title: 'Could Not Load Ledgers',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final currencyCode =
              state.activeBook?.currencyCode ??
              state.settings.defaultCurrencyCode;
          final effectiveFlat =
              _viewMode == _LedgerViewMode.flat || _query.trim().isNotEmpty;

          final nodes = effectiveFlat
              ? LedgerTreeViewModel.buildFlatList(
                  ledgers: state.ledgers,
                  tree: state.ledgerTree,
                  typeFilter: _typeFilter,
                  showArchived: _showArchived,
                  query: _query,
                )
              : LedgerTreeViewModel.buildVisibleTree(
                  tree: state.ledgerTree,
                  expandedIds: _expandedIds,
                  typeFilter: _typeFilter,
                  showArchived: _showArchived,
                );

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  AppSpacing.sm,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AppSegmentedSelector<LedgerType>(
                      options: const [
                        AppSegmentOption(
                          value: LedgerType.expense,
                          label: 'Expense',
                        ),
                        AppSegmentOption(
                          value: LedgerType.income,
                          label: 'Income',
                        ),
                      ],
                      selected: _typeFilter,
                      onChanged: (next) => setState(() => _typeFilter = next),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    AppTextField(
                      controller: _searchController,
                      hint: 'Search ledgers...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      onChanged: (val) => setState(() => _query = val),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      children: [
                        if (!effectiveFlat) ...[
                          TextButton(
                            onPressed: () => _expandAll(state.ledgers),
                            child: const Text('Expand All'),
                          ),
                          TextButton(
                            onPressed: _collapseAll,
                            child: const Text('Collapse All'),
                          ),
                        ],
                        const Spacer(),
                        FilterChip(
                          label: const Text('Archived'),
                          selected: _showArchived,
                          onSelected: (val) =>
                              setState(() => _showArchived = val),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: nodes.isEmpty
                    ? AppEmptyState(
                        icon: Icons.account_tree_outlined,
                        title: 'No Ledgers Found',
                        description:
                            'Create a main ledger to organize your finances.',
                        actionLabel: 'Add Main Ledger',
                        onAction: () => context.push(
                          '/ledgers/new?type=${_typeFilter.name}',
                        ),
                      )
                    : ListView.separated(
                        itemCount: nodes.length,
                        separatorBuilder: (_, _) => const Divider(),
                        itemBuilder: (context, index) {
                          final node = nodes[index];
                          final ledger = node.ledger;
                          final isExpanded = _expandedIds.contains(ledger.id);
                          final amountMinor = _rolledUpAmountMinor(
                            state,
                            ledger,
                          );

                          return Row(
                            children: [
                              Expanded(
                                child: LedgerListTile(
                                  name: ledger.name,
                                  subtitle:
                                      effectiveFlat && ledger.parentId != null
                                      ? node.breadcrumb
                                      : ledger.isArchived
                                      ? 'Archived'
                                      : null,
                                  minorUnits: amountMinor,
                                  currencyCode: currencyCode,
                                  tone: ledger.type == LedgerType.income
                                      ? AmountTone.income
                                      : AmountTone.expense,
                                  icon: LedgerIconCatalog.resolve(ledger.icon),
                                  accentColor: Color(ledger.color),
                                  depth: effectiveFlat ? 0 : node.depth,
                                  hasChildren:
                                      !effectiveFlat && node.hasChildren,
                                  isExpanded: isExpanded,
                                  onTap: () {
                                    if (!effectiveFlat && node.hasChildren) {
                                      setState(() {
                                        if (isExpanded) {
                                          _expandedIds.remove(ledger.id);
                                        } else {
                                          _expandedIds.add(ledger.id);
                                        }
                                      });
                                    } else {
                                      context.push('/ledgers/${ledger.id}');
                                    }
                                  },
                                ),
                              ),
                              IconButton(
                                tooltip: 'Open ${ledger.name}',
                                onPressed: () =>
                                    context.push('/ledgers/${ledger.id}'),
                                icon: const Icon(
                                  Icons.open_in_new_rounded,
                                  size: AppIconSizes.sm,
                                ),
                              ),
                              if (ledger.allowChildren && !ledger.isArchived)
                                IconButton(
                                  tooltip: 'Add Sub-Ledger to ${ledger.name}',
                                  onPressed: () => context.push(
                                    '/ledgers/new-sub/${ledger.id}',
                                  ),
                                  icon: const Icon(
                                    Icons.add_circle_outline_rounded,
                                    size: AppIconSizes.sm,
                                  ),
                                ),
                              IconButton(
                                tooltip: 'Edit ${ledger.name}',
                                onPressed: () =>
                                    context.push('/ledgers/edit/${ledger.id}'),
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: AppIconSizes.sm,
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
