import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/activity/presentation/activity_filter_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';

/// All-transactions feed with search, type/date/ledger/account filters, and
/// lazy date-grouped rendering.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  final TextEditingController _searchController = TextEditingController();
  ActivityFilterState _filters = const ActivityFilterState();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickDateRange() async {
    final initialRange =
        (_filters.startDate != null && _filters.endDate != null)
        ? DateTimeRange(
            start: _filters.startDate!.toLocal(),
            end: _filters.endDate!.toLocal(),
          )
        : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(1990),
      lastDate: DateTime(DateTime.now().year + 5),
      initialDateRange: initialRange,
    );
    if (picked != null && mounted) {
      setState(() {
        _filters = _filters.copyWith(
          startDate: picked.start.toUtc(),
          endDate: picked.end.toUtc(),
        );
      });
    }
  }

  Future<void> _pickLedger() async {
    final chosen = await LedgerSelectorSheet.show(
      context,
      title: 'Filter by Ledger',
      selectedLedgerId: _filters.ledgerId,
    );
    if (chosen != null && mounted) {
      setState(() {
        _filters = _filters.copyWith(ledgerId: chosen.id);
      });
    }
  }

  Future<void> _pickAccount(FinanceState state) async {
    final chosen = await AppBottomSheet.show<Account>(
      context,
      title: 'Filter by Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: state.accounts
            .map(
              (acc) => ListTile(
                title: Text(acc.name),
                trailing: acc.id == _filters.accountId
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(context).pop(acc),
              ),
            )
            .toList(),
      ),
    );
    if (chosen != null && mounted) {
      setState(() {
        _filters = _filters.copyWith(accountId: chosen.id);
      });
    }
  }

  String _formatDateHeader(DateTime dayUtc) {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    if (dayUtc == today) return 'Today';
    if (dayUtc == yesterday) return 'Yesterday';
    return DateFormat.yMMMEd().format(dayUtc.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          if (_filters.hasActiveFilters)
            IconButton(
              tooltip: 'Clear Filters',
              onPressed: () {
                _searchController.clear();
                setState(() => _filters = const ActivityFilterState());
              },
              icon: const Icon(Icons.filter_alt_off_outlined),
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
          title: 'Could Not Load Activity',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final accountMap = {for (final a in state.accounts) a.id: a};
          final filtered = ActivityFilterViewModel.filter(
            transactionsDesc: state.transactionIndex.byDateDesc,
            ledgerTree: state.ledgerTree,
            filters: _filters,
          );
          final items = ActivityFilterViewModel.groupByDate(filtered);

          final selectedLedger = _filters.ledgerId != null
              ? state.ledgerTree.byId(_filters.ledgerId!)
              : null;
          final selectedAccount = _filters.accountId != null
              ? accountMap[_filters.accountId!]
              : null;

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
                    AppTextField(
                      controller: _searchController,
                      hint: 'Search note, ledger, or reference...',
                      prefixIcon: const Icon(Icons.search_rounded),
                      onChanged: (val) => setState(
                        () => _filters = _filters.copyWith(query: val),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppSegmentedSelector<ActivityTypeFilter>(
                      options: const [
                        AppSegmentOption(
                          value: ActivityTypeFilter.all,
                          label: 'All',
                        ),
                        AppSegmentOption(
                          value: ActivityTypeFilter.income,
                          label: 'Income',
                        ),
                        AppSegmentOption(
                          value: ActivityTypeFilter.expense,
                          label: 'Expense',
                        ),
                        AppSegmentOption(
                          value: ActivityTypeFilter.transfer,
                          label: 'Transfer',
                        ),
                      ],
                      selected: _filters.typeFilter,
                      onChanged: (next) => setState(
                        () => _filters = _filters.copyWith(typeFilter: next),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          FilterChip(
                            avatar: const Icon(
                              Icons.date_range_outlined,
                              size: AppIconSizes.xs,
                            ),
                            label: Text(
                              _filters.startDate != null &&
                                      _filters.endDate != null
                                  ? '${DateFormat.MMMd().format(_filters.startDate!.toLocal())} - ${DateFormat.MMMd().format(_filters.endDate!.toLocal())}'
                                  : 'Date Range',
                            ),
                            selected: _filters.startDate != null,
                            onSelected: (_) => _pickDateRange(),
                            onDeleted: _filters.startDate != null
                                ? () => setState(
                                    () => _filters = _filters.copyWith(
                                      clearDateRange: true,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          FilterChip(
                            avatar: const Icon(
                              Icons.account_tree_outlined,
                              size: AppIconSizes.xs,
                            ),
                            label: Text(selectedLedger?.name ?? 'Ledger'),
                            selected: selectedLedger != null,
                            onSelected: (_) => _pickLedger(),
                            onDeleted: selectedLedger != null
                                ? () => setState(
                                    () => _filters = _filters.copyWith(
                                      clearLedger: true,
                                    ),
                                  )
                                : null,
                          ),
                          const SizedBox(width: AppSpacing.xs),
                          FilterChip(
                            avatar: const Icon(
                              Icons.account_balance_wallet_outlined,
                              size: AppIconSizes.xs,
                            ),
                            label: Text(selectedAccount?.name ?? 'Account'),
                            selected: selectedAccount != null,
                            onSelected: (_) => _pickAccount(state),
                            onDeleted: selectedAccount != null
                                ? () => setState(
                                    () => _filters = _filters.copyWith(
                                      clearAccount: true,
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: items.isEmpty
                    ? AppEmptyState(
                        icon: Icons.receipt_long_outlined,
                        title: _filters.hasActiveFilters
                            ? 'No Matching Transactions'
                            : 'No Transactions Yet',
                        description: _filters.hasActiveFilters
                            ? 'Try adjusting your filters or search query.'
                            : 'Tap Add below to record your first transaction.',
                        actionLabel: _filters.hasActiveFilters
                            ? 'Clear Filters'
                            : null,
                        onAction: _filters.hasActiveFilters
                            ? () {
                                _searchController.clear();
                                setState(
                                  () => _filters = const ActivityFilterState(),
                                );
                              }
                            : null,
                      )
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, index) {
                          final item = items[index];
                          switch (item) {
                            case ActivityDateHeader(:final dayUtc):
                              return Container(
                                color: theme.colorScheme.surfaceContainerLow,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.lg,
                                  vertical: AppSpacing.sm,
                                ),
                                child: Text(
                                  _formatDateHeader(dayUtc),
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              );
                            case ActivityTransactionItem(:final transaction):
                              final tx = transaction;
                              final ledger = tx.ledgerId != null
                                  ? state.ledgerTree.byId(tx.ledgerId!)
                                  : null;
                              final sourceAcc = accountMap[tx.accountId];
                              final destAcc = tx.destinationAccountId != null
                                  ? accountMap[tx.destinationAccountId!]
                                  : null;

                              final title =
                                  tx.note ??
                                  ledger?.name ??
                                  (tx.type == TransactionType.transfer
                                      ? 'Transfer'
                                      : 'Adjustment');

                              final subtitleParts = <String>[
                                if (tx.type == TransactionType.transfer)
                                  '${sourceAcc?.name ?? ''} → ${destAcc?.name ?? ''}'
                                else ...[
                                  if (ledger != null) ledger.name,
                                  if (sourceAcc != null) sourceAcc.name,
                                ],
                                if (tx.referenceNumber != null)
                                  '#${tx.referenceNumber}',
                              ];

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

                              return Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TransactionListTile(
                                    title: title,
                                    subtitle: subtitleParts.join(' • '),
                                    minorUnits: tx.amountMinor,
                                    currencyCode: tx.currencyCode,
                                    kind: kind,
                                    emoji: ledger != null
                                        ? LedgerIconCatalog.emojiFor(
                                            ledger.icon,
                                          )
                                        : null,
                                    icon: ledger != null
                                        ? LedgerIconCatalog.resolve(ledger.icon)
                                        : null,
                                    onTap: () =>
                                        context.push('/activity/${tx.id}'),
                                  ),
                                  const Divider(),
                                ],
                              );
                          }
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
