import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/contacts/presentation/contact_view_model.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:my_expense_book/features/search/presentation/global_search_engine.dart';

class GlobalSearchScreen extends ConsumerStatefulWidget {
  const GlobalSearchScreen({super.key});

  @override
  ConsumerState<GlobalSearchScreen> createState() => _GlobalSearchScreenState();
}

class _GlobalSearchScreenState extends ConsumerState<GlobalSearchScreen> {
  final _queryController = TextEditingController();
  Timer? _debounce;
  GlobalSearchFilter _filter = const GlobalSearchFilter();

  FinanceState? _cachedState;
  GlobalSearchIndex? _cachedIndex;

  @override
  void dispose() {
    _debounce?.cancel();
    _queryController.dispose();
    super.dispose();
  }

  GlobalSearchIndex _indexFor(FinanceState state) {
    if (!identical(_cachedState, state) || _cachedIndex == null) {
      _cachedState = state;
      _cachedIndex = GlobalSearchIndex(state);
    }
    return _cachedIndex!;
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 220), () {
      if (!mounted) return;
      setState(() {
        _filter = _filter.copyWith(query: value);
      });
    });
  }

  void _applyImmediateQuery(String value) {
    _debounce?.cancel();
    _queryController.text = value;
    _queryController.selection = TextSelection.collapsed(offset: value.length);
    setState(() {
      _filter = _filter.copyWith(query: value);
    });
  }

  void _recordQueryIfNeeded() {
    final q = _queryController.text.trim();
    if (q.isNotEmpty) {
      ref.read(financeStateProvider.notifier).recordRecentSearch(q);
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final initial = (_filter.startDate != null && _filter.endDate != null)
        ? DateTimeRange(start: _filter.startDate!, end: _filter.endDate!)
        : null;
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: initial,
    );
    if (picked != null && mounted) {
      setState(() {
        _filter = _filter.copyWith(
          startDate: picked.start,
          endDate: picked.end,
        );
      });
    }
  }

  Future<void> _pickAmountRange() async {
    final minController = TextEditingController(
      text: _filter.minAmountMinor != null
          ? MoneyInputParser.formatEditable(_filter.minAmountMinor!)
          : '',
    );
    final maxController = TextEditingController(
      text: _filter.maxAmountMinor != null
          ? MoneyInputParser.formatEditable(_filter.maxAmountMinor!)
          : '',
    );

    final applied = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Amount Range'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppTextField(
              controller: minController,
              label: 'Min Amount',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              controller: maxController,
              label: 'Max Amount',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              minController.clear();
              maxController.clear();
              Navigator.of(dialogContext).pop(true);
            },
            child: const Text('Clear'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Apply'),
          ),
        ],
      ),
    );

    if (applied == true && mounted) {
      final minVal = MoneyInputParser.tryParseMinor(minController.text);
      final maxVal = MoneyInputParser.tryParseMinor(maxController.text);
      setState(() {
        _filter = _filter.copyWith(
          minAmountMinor: minVal,
          clearMinAmount: minVal == null,
          maxAmountMinor: maxVal,
          clearMaxAmount: maxVal == null,
        );
      });
    }

    minController.dispose();
    maxController.dispose();
  }

  Future<void> _pickTransactionType() async {
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Transaction Type',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('All Types'),
            trailing: _filter.transactionType == null
                ? const Icon(Icons.check_rounded)
                : null,
            onTap: () => Navigator.of(context).pop('all'),
          ),
          for (final type in [
            TransactionType.expense,
            TransactionType.income,
            TransactionType.transfer,
          ])
            ListTile(
              title: Text(_typeLabel(type)),
              trailing: _filter.transactionType == type
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(type.name),
            ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      if (chosen == 'all') {
        _filter = _filter.copyWith(clearTransactionType: true);
      } else {
        _filter = _filter.copyWith(
          transactionType: TransactionType.values.byName(chosen),
        );
      }
    });
  }

  Future<void> _pickAccount(FinanceState state) async {
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Filter by Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('All Accounts'),
            trailing: _filter.accountId == null
                ? const Icon(Icons.check_rounded)
                : null,
            onTap: () => Navigator.of(context).pop(''),
          ),
          ...state.accounts.map(
            (acc) => ListTile(
              title: Text(acc.isArchived ? '${acc.name} (Archived)' : acc.name),
              trailing: _filter.accountId == acc.id
                  ? const Icon(Icons.check_rounded)
                  : null,
              onTap: () => Navigator.of(context).pop(acc.id),
            ),
          ),
        ],
      ),
    );
    if (chosen == null || !mounted) return;
    setState(() {
      _filter = chosen.isEmpty
          ? _filter.copyWith(clearAccountId: true)
          : _filter.copyWith(accountId: chosen);
    });
  }

  Future<void> _pickLedger() async {
    final chosen = await LedgerSelectorSheet.show(
      context,
      selectedLedgerId: _filter.ledgerId,
      title: 'Filter by Ledger',
    );
    if (chosen != null && mounted) {
      setState(() {
        _filter = _filter.copyWith(ledgerId: chosen.id);
      });
    }
  }

  String _typeLabel(TransactionType type) => switch (type) {
    TransactionType.expense => 'Expense',
    TransactionType.income => 'Income',
    TransactionType.transfer => 'Transfer',
    TransactionType.adjustment => 'Adjustment',
  };

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final dateFmt = DateFormat.yMMMd();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _queryController,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onQueryChanged,
          onSubmitted: (value) {
            _applyImmediateQuery(value);
            _recordQueryIfNeeded();
          },
          decoration: InputDecoration(
            hintText: 'Search transactions, ledgers, accounts...',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            suffixIcon:
                _queryController.text.isNotEmpty || _filter.query.isNotEmpty
                ? IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => _applyImmediateQuery(''),
                  )
                : null,
          ),
        ),
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load data',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final index = _indexFor(state);
          final accountBalances = ref.watch(accountBalancesProvider);
          final results = index.search(_filter);
          final selectedAccount = _filter.accountId != null
              ? index.accountMap[_filter.accountId!]
              : null;
          final selectedLedger = _filter.ledgerId != null
              ? index.ledgerTree.byId(_filter.ledgerId!)
              : null;

          return Column(
            children: [
              // Filter & Sort bar
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.xs,
                  ),
                  children: [
                    PopupMenuButton<GlobalSearchSort>(
                      onSelected: (sort) => setState(
                        () => _filter = _filter.copyWith(sort: sort),
                      ),
                      itemBuilder: (context) => [
                        for (final sort in GlobalSearchSort.values)
                          PopupMenuItem(value: sort, child: Text(sort.label)),
                      ],
                      child: Chip(
                        avatar: const Icon(Icons.sort_rounded, size: 16),
                        label: Text(_filter.sort.label),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    InputChip(
                      label: Text(
                        _filter.startDate != null && _filter.endDate != null
                            ? '${dateFmt.format(_filter.startDate!)} – ${dateFmt.format(_filter.endDate!)}'
                            : 'Date Range',
                      ),
                      selected: _filter.startDate != null,
                      onPressed: _pickDateRange,
                      onDeleted: _filter.startDate != null
                          ? () => setState(
                              () => _filter = _filter.copyWith(
                                clearStartDate: true,
                                clearEndDate: true,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    InputChip(
                      label: Text(
                        _filter.minAmountMinor != null ||
                                _filter.maxAmountMinor != null
                            ? 'Amount'
                            : 'Amount Range',
                      ),
                      selected:
                          _filter.minAmountMinor != null ||
                          _filter.maxAmountMinor != null,
                      onPressed: _pickAmountRange,
                      onDeleted:
                          _filter.minAmountMinor != null ||
                              _filter.maxAmountMinor != null
                          ? () => setState(
                              () => _filter = _filter.copyWith(
                                clearMinAmount: true,
                                clearMaxAmount: true,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    InputChip(
                      label: Text(
                        _filter.transactionType != null
                            ? _typeLabel(_filter.transactionType!)
                            : 'Type',
                      ),
                      selected: _filter.transactionType != null,
                      onPressed: _pickTransactionType,
                      onDeleted: _filter.transactionType != null
                          ? () => setState(
                              () => _filter = _filter.copyWith(
                                clearTransactionType: true,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    InputChip(
                      label: Text(selectedAccount?.name ?? 'Account'),
                      selected: _filter.accountId != null,
                      onPressed: () => _pickAccount(state),
                      onDeleted: _filter.accountId != null
                          ? () => setState(
                              () => _filter = _filter.copyWith(
                                clearAccountId: true,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(width: AppSpacing.xs),
                    InputChip(
                      label: Text(selectedLedger?.name ?? 'Ledger'),
                      selected: _filter.ledgerId != null,
                      onPressed: _pickLedger,
                      onDeleted: _filter.ledgerId != null
                          ? () => setState(
                              () => _filter = _filter.copyWith(
                                clearLedgerId: true,
                              ),
                            )
                          : null,
                    ),
                    if (_filter.hasAnyFilter) ...[
                      const SizedBox(width: AppSpacing.xs),
                      ActionChip(
                        label: const Text('Clear Filters'),
                        onPressed: () => setState(
                          () => _filter = GlobalSearchFilter(
                            query: _filter.query,
                            sort: _filter.sort,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: _filter.isBlank
                    ? _RecentSearchesView(
                        recentSearches: state.settings.recentSearches,
                        onSelect: _applyImmediateQuery,
                        onClearHistory: () => ref
                            .read(financeStateProvider.notifier)
                            .clearRecentSearches(),
                      )
                    : results.isEmpty
                    ? AppEmptyState(
                        icon: Icons.search_off_rounded,
                        title: 'No matching results',
                        description:
                            'Try a different keyword or clear active filters.',
                        actionLabel: 'Clear Search & Filters',
                        onAction: () {
                          _debounce?.cancel();
                          _queryController.clear();
                          setState(() => _filter = const GlobalSearchFilter());
                        },
                      )
                    : CustomScrollView(
                        slivers: [
                          if (results.transactions.isNotEmpty) ...[
                            _SectionHeaderSliver(
                              title:
                                  'Transactions (${results.transactions.length})',
                            ),
                            SliverList.separated(
                              itemCount: results.transactions.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final tx = results.transactions[i];
                                final acc = index.accountMap[tx.accountId];
                                final ledgerPath = tx.ledgerId != null
                                    ? index.ledgerPaths[tx.ledgerId!]
                                    : null;
                                final contact = tx.contactId != null
                                    ? index.contactMap[tx.contactId!]
                                    : null;
                                final kind = switch (tx.type) {
                                  TransactionType.income =>
                                    TransactionKind.income,
                                  TransactionType.expense =>
                                    TransactionKind.expense,
                                  TransactionType.transfer ||
                                  TransactionType.adjustment =>
                                    TransactionKind.transfer,
                                };
                                final title =
                                    (tx.note != null &&
                                        tx.note!.trim().isNotEmpty)
                                    ? tx.note!.trim()
                                    : (ledgerPath ?? _typeLabel(tx.type));
                                final subtitle = [
                                  dateFmt.format(tx.transactionDate.toLocal()),
                                  ?ledgerPath,
                                  if (acc != null) acc.name,
                                  if (contact != null) contact.name,
                                ].join(' • ');

                                return TransactionListTile(
                                  title: title,
                                  subtitle: subtitle,
                                  minorUnits: tx.amountMinor,
                                  kind: kind,
                                  currencyCode: tx.currencyCode,
                                  onTap: () {
                                    _recordQueryIfNeeded();
                                    context.push('/activity/${tx.id}');
                                  },
                                );
                              },
                            ),
                          ],
                          if (results.ledgers.isNotEmpty) ...[
                            _SectionHeaderSliver(
                              title: 'Ledgers (${results.ledgers.length})',
                            ),
                            SliverList.separated(
                              itemCount: results.ledgers.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final ledger = results.ledgers[i];
                                final path =
                                    index.ledgerPaths[ledger.id] ?? ledger.name;
                                return ListTile(
                                  leading: const Icon(
                                    Icons.account_tree_outlined,
                                  ),
                                  title: Text(ledger.name),
                                  subtitle: Text(
                                    path != ledger.name
                                        ? path
                                        : ledger.type.name.toUpperCase(),
                                  ),
                                  trailing: ledger.isArchived
                                      ? const AppStatusBadge(
                                          label: 'Archived',
                                          tone: StatusTone.warning,
                                        )
                                      : Icon(
                                          Icons.chevron_right_rounded,
                                          color: colorScheme.onSurfaceVariant,
                                        ),
                                  onTap: () {
                                    _recordQueryIfNeeded();
                                    context.push('/ledgers/${ledger.id}');
                                  },
                                );
                              },
                            ),
                          ],
                          if (results.accounts.isNotEmpty) ...[
                            _SectionHeaderSliver(
                              title: 'Accounts (${results.accounts.length})',
                            ),
                            SliverList.separated(
                              itemCount: results.accounts.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final account = results.accounts[i];
                                final balance =
                                    accountBalances[account.id] ??
                                    account.openingBalanceMinor;
                                return ListTile(
                                  leading: const Icon(
                                    Icons.account_balance_wallet_outlined,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(child: Text(account.name)),
                                      if (account.isArchived) ...[
                                        const SizedBox(width: AppSpacing.xs),
                                        const AppStatusBadge(
                                          label: 'Archived',
                                          tone: StatusTone.warning,
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(
                                    account.type.name.toUpperCase(),
                                  ),
                                  trailing: AmountDisplay(
                                    minorUnits: balance,
                                    currencyCode: account.currencyCode,
                                    size: AmountSize.small,
                                  ),
                                  onTap: () {
                                    _recordQueryIfNeeded();
                                    context.push('/accounts/${account.id}');
                                  },
                                );
                              },
                            ),
                          ],
                          if (results.contacts.isNotEmpty) ...[
                            _SectionHeaderSliver(
                              title: 'Contacts (${results.contacts.length})',
                            ),
                            SliverList.separated(
                              itemCount: results.contacts.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final contact = results.contacts[i];
                                return ListTile(
                                  leading: const Icon(
                                    Icons.person_outline_rounded,
                                  ),
                                  title: Row(
                                    children: [
                                      Flexible(child: Text(contact.name)),
                                      if (contact.isArchived) ...[
                                        const SizedBox(width: AppSpacing.xs),
                                        const AppStatusBadge(
                                          label: 'Archived',
                                          tone: StatusTone.warning,
                                        ),
                                      ],
                                    ],
                                  ),
                                  subtitle: Text(contact.type.displayLabel),
                                  trailing: Icon(
                                    Icons.chevron_right_rounded,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                  onTap: () {
                                    _recordQueryIfNeeded();
                                    context.push('/contacts/${contact.id}');
                                  },
                                );
                              },
                            ),
                          ],
                          if (results.budgets.isNotEmpty) ...[
                            _SectionHeaderSliver(
                              title: 'Budgets (${results.budgets.length})',
                            ),
                            SliverList.separated(
                              itemCount: results.budgets.length,
                              separatorBuilder: (_, _) =>
                                  const Divider(height: 1),
                              itemBuilder: (context, i) {
                                final budget = results.budgets[i];
                                final ledgerName =
                                    index.ledgerPaths[budget.ledgerId] ??
                                    'Ledger';
                                return ListTile(
                                  leading: const Icon(Icons.pie_chart_outline),
                                  title: Text(ledgerName),
                                  subtitle: Text(budget.periodType.name),
                                  trailing: AmountDisplay(
                                    minorUnits: budget.amountMinor,
                                    currencyCode:
                                        state.settings.defaultCurrencyCode,
                                    size: AmountSize.small,
                                  ),
                                  onTap: () {
                                    _recordQueryIfNeeded();
                                    context.push('/budgets/${budget.id}');
                                  },
                                );
                              },
                            ),
                          ],
                          const SliverToBoxAdapter(
                            child: SizedBox(height: AppSpacing.xxl),
                          ),
                        ],
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionHeaderSliver extends StatelessWidget {
  const _SectionHeaderSliver({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SliverToBoxAdapter(
      child: Container(
        color: theme.colorScheme.surfaceContainerLow,
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.lg,
          vertical: AppSpacing.sm,
        ),
        child: Text(
          title,
          style: theme.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _RecentSearchesView extends StatelessWidget {
  const _RecentSearchesView({
    required this.recentSearches,
    required this.onSelect,
    required this.onClearHistory,
  });

  final List<String> recentSearches;
  final ValueChanged<String> onSelect;
  final VoidCallback onClearHistory;

  @override
  Widget build(BuildContext context) {
    if (recentSearches.isEmpty) {
      return const AppEmptyState(
        icon: Icons.search_rounded,
        title: 'Search everything locally',
        description:
            'Find transactions, ledgers, accounts, contacts, and budgets by keyword, date range, or amount.',
      );
    }

    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Recent Searches',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            TextButton(
              onPressed: onClearHistory,
              child: const Text('Clear History'),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        for (final query in recentSearches)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.history_rounded),
            title: Text(query),
            trailing: const Icon(Icons.north_west_rounded, size: 18),
            onTap: () => onSelect(query),
          ),
      ],
    );
  }
}
