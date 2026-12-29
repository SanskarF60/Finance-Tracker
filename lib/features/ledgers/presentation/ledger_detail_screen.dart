import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';
import 'package:intl/intl.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/budget.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';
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
  final _searchController = TextEditingController();
  final _subCategorySearchController = TextEditingController();
  bool _includeDescendants = true;
  String _searchQuery = '';
  String _subCategoryQuery = '';
  bool _sortNewestFirst = true;
  String? _selectedSubLedgerId;
  double? _minAmount;
  double? _maxAmount;

  @override
  void dispose() {
    _searchController.dispose();
    _subCategorySearchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      !_includeDescendants ||
      !_sortNewestFirst ||
      _selectedSubLedgerId != null ||
      _minAmount != null ||
      _maxAmount != null;

  Future<void> _showCategorySheet(
    BuildContext context, {
    required Ledger referenceLedger,
    bool isEditing = false,
  }) async {
    final nameCtrl = TextEditingController(
      text: isEditing ? referenceLedger.name : '',
    );
    var iconKey = referenceLedger.icon;
    final emojiCtrl = TextEditingController(
      text: LedgerIconCatalog.emojiFor(iconKey),
    );
    var colorValue = referenceLedger.color;
    var parentId = isEditing ? referenceLedger.parentId : referenceLedger.id;
    final allLedgers =
        ref.read(financeStateProvider).asData?.value.ledgers ?? const [];
    final parentOptions = allLedgers
        .where(
          (l) =>
              !l.isArchived &&
              l.allowChildren &&
              l.type == referenceLedger.type &&
              (!isEditing || l.id != referenceLedger.id),
        )
        .toList();
    var isSaving = false;
    String? errorText;

    await AppBottomSheet.show<void>(
      context,
      title: isEditing ? 'Edit Category' : 'New Sub-Category',
      child: StatefulBuilder(
        builder: (context, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      controller: nameCtrl,
                      autofocus: true,
                      textCapitalization: TextCapitalization.words,
                      decoration: InputDecoration(
                        labelText: isEditing
                            ? 'Category Name'
                            : 'Sub-Category Name',
                        errorText: errorText,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  SizedBox(
                    width: 64,
                    child: TextField(
                      controller: emojiCtrl,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22),
                      decoration: const InputDecoration(
                        labelText: 'Emoji',
                        contentPadding: EdgeInsets.symmetric(vertical: 14),
                      ),
                      onChanged: (v) {
                        final trimmed = v.trim();
                        if (trimmed.isNotEmpty) {
                          final single = trimmed.characters.last;
                          iconKey = single;
                          if (emojiCtrl.text != single) {
                            emojiCtrl.value = TextEditingValue(
                              text: single,
                              selection: TextSelection.collapsed(
                                offset: single.length,
                              ),
                            );
                          }
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              DropdownButtonFormField<String?>(
                initialValue: parentOptions.any((l) => l.id == parentId)
                    ? parentId
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Parent Category',
                  contentPadding: EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('None (Main Category)'),
                  ),
                  for (final p in parentOptions)
                    DropdownMenuItem<String?>(
                      value: p.id,
                      child: Text(
                        '${LedgerIconCatalog.emojiFor(p.icon)} ${p.name}',
                      ),
                    ),
                ],
                onChanged: (val) => setSheetState(() => parentId = val),
              ),
              const SizedBox(height: AppSpacing.md),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: LedgerIconCatalog.paletteColors.map((hex) {
                  final selected = hex == colorValue;
                  return GestureDetector(
                    onTap: () => setSheetState(() => colorValue = hex),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(hex),
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(color: Colors.white, width: 2.5)
                            : null,
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: isEditing ? 'Save Changes' : 'Create Sub-Category',
                isLoading: isSaving,
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) {
                    setSheetState(() => errorText = 'Name is required.');
                    return;
                  }
                  setSheetState(() {
                    isSaving = true;
                    errorText = null;
                  });
                  final now = DateTime.now().toUtc();
                  final target = isEditing
                      ? referenceLedger.copyWith(
                          name: name,
                          parentId: parentId,
                          icon: iconKey,
                          color: colorValue,
                          updatedAt: now,
                        )
                      : Ledger(
                          id: const Uuid().v4(),
                          name: name,
                          type: referenceLedger.type,
                          parentId: parentId,
                          allowChildren: true,
                          icon: iconKey,
                          color: colorValue,
                          createdAt: now,
                          updatedAt: now,
                        );
                  await ref
                      .read(financeStateProvider.notifier)
                      .saveLedger(target);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showSetBudgetSheet(
    BuildContext context,
    Ledger ledger,
  ) async {
    final amountCtrl = TextEditingController();
    var period = BudgetPeriodType.monthly;
    var isSaving = false;
    String? errorText;

    await AppBottomSheet.show<void>(
      context,
      title: 'Set Budget',
      child: StatefulBuilder(
        builder: (context, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: amountCtrl,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Budget Amount',
                  hintText: 'e.g. 5000',
                  errorText: errorText,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  for (final p in const [
                    (value: BudgetPeriodType.monthly, label: 'Monthly'),
                    (value: BudgetPeriodType.yearly, label: 'Yearly'),
                    (value: BudgetPeriodType.custom, label: 'One-Time'),
                  ]) ...[
                    Expanded(
                      child: ChoiceChip(
                        showCheckmark: false,
                        label: SizedBox(
                          width: double.infinity,
                          child: Text(p.label, textAlign: TextAlign.center),
                        ),
                        selected: period == p.value,
                        onSelected: (_) =>
                            setSheetState(() => period = p.value),
                      ),
                    ),
                    if (p.value != BudgetPeriodType.custom)
                      const SizedBox(width: AppSpacing.xs),
                  ],
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              AppPrimaryButton(
                label: 'Save Budget',
                isLoading: isSaving,
                onPressed: () async {
                  final parsed = double.tryParse(amountCtrl.text.trim());
                  if (parsed == null || parsed <= 0) {
                    setSheetState(
                      () => errorText = 'Enter a valid amount greater than 0.',
                    );
                    return;
                  }
                  setSheetState(() {
                    isSaving = true;
                    errorText = null;
                  });
                  final now = DateTime.now().toUtc();
                  final endDate = switch (period) {
                    BudgetPeriodType.monthly => DateTime.utc(
                      now.year,
                      now.month + 1,
                      now.day,
                    ),
                    BudgetPeriodType.yearly => DateTime.utc(
                      now.year + 1,
                      now.month,
                      now.day,
                    ),
                    _ => now.add(const Duration(days: 30)),
                  };
                  final budget = Budget(
                    id: const Uuid().v4(),
                    ledgerId: ledger.id,
                    amountMinor: (parsed * 100).round(),
                    periodType: period,
                    startDate: now,
                    endDate: endDate,
                    cycleStartDay: period == BudgetPeriodType.monthly ? 1 : null,
                    isActive: true,
                  );
                  await ref
                      .read(financeStateProvider.notifier)
                      .saveBudget(budget);
                  if (context.mounted) {
                    Navigator.of(context).pop();
                  }
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _showFilterSheet(
    BuildContext context,
    List<Ledger> subLedgers,
  ) async {
    var tempIncludeDescendants = _includeDescendants;
    var tempSortNewest = _sortNewestFirst;
    var tempSubLedgerId = _selectedSubLedgerId;
    final minCtrl = TextEditingController(
      text: _minAmount != null ? _minAmount!.toStringAsFixed(0) : '',
    );
    final maxCtrl = TextEditingController(
      text: _maxAmount != null ? _maxAmount!.toStringAsFixed(0) : '',
    );

    await AppBottomSheet.show<void>(
      context,
      title: 'Filter & Sort',
      child: StatefulBuilder(
        builder: (context, setSheetState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Scope', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('All (incl. Sub-Categories)'),
                    selected: tempIncludeDescendants,
                    onSelected: (_) =>
                        setSheetState(() => tempIncludeDescendants = true),
                  ),
                  ChoiceChip(
                    label: const Text('Direct Only'),
                    selected: !tempIncludeDescendants,
                    onSelected: (_) =>
                        setSheetState(() => tempIncludeDescendants = false),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Sort By', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              Wrap(
                spacing: AppSpacing.xs,
                children: [
                  ChoiceChip(
                    label: const Text('Newest First'),
                    selected: tempSortNewest,
                    onSelected: (_) =>
                        setSheetState(() => tempSortNewest = true),
                  ),
                  ChoiceChip(
                    label: const Text('Oldest First'),
                    selected: !tempSortNewest,
                    onSelected: (_) =>
                        setSheetState(() => tempSortNewest = false),
                  ),
                ],
              ),
              if (subLedgers.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                Text(
                  'Sub-Category',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: AppSpacing.xs),
                Wrap(
                  spacing: AppSpacing.xs,
                  runSpacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('All'),
                      selected: tempSubLedgerId == null,
                      onSelected: (_) =>
                          setSheetState(() => tempSubLedgerId = null),
                    ),
                    for (final sub in subLedgers)
                      ChoiceChip(
                        label: Text(sub.name),
                        selected: tempSubLedgerId == sub.id,
                        onSelected: (_) =>
                            setSheetState(() => tempSubLedgerId = sub.id),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.md),
              Text('Price Range', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: minCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Min',
                        hintText: '0',
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: TextField(
                      controller: maxCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Max',
                        hintText: 'Any',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: AppSecondaryButton(
                      label: 'Reset',
                      onPressed: () {
                        setState(() {
                          _includeDescendants = true;
                          _sortNewestFirst = true;
                          _selectedSubLedgerId = null;
                          _minAmount = null;
                          _maxAmount = null;
                        });
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: AppPrimaryButton(
                      label: 'Apply',
                      onPressed: () {
                        setState(() {
                          _includeDescendants = tempIncludeDescendants;
                          _sortNewestFirst = tempSortNewest;
                          _selectedSubLedgerId = tempSubLedgerId;
                          _minAmount = double.tryParse(minCtrl.text.trim());
                          _maxAmount = double.tryParse(maxCtrl.text.trim());
                        });
                        Navigator.of(context).pop();
                      },
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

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

        final baseTransactions = _includeDescendants
            ? data.descendantTransactions
            : data.directTransactions;
        final q = _searchQuery.trim().toLowerCase();
        final visibleTransactions = baseTransactions.where((tx) {
          if (_selectedSubLedgerId != null &&
              tx.ledgerId != _selectedSubLedgerId) {
            return false;
          }
          final amount = tx.amountMinor / 100.0;
          if (_minAmount != null && amount < _minAmount!) return false;
          if (_maxAmount != null && amount > _maxAmount!) return false;
          if (q.isNotEmpty) {
            final txLedger = state.ledgerTree.byId(tx.ledgerId ?? '');
            final noteMatch = (tx.note ?? '').toLowerCase().contains(q);
            final refMatch = (tx.referenceNumber ?? '').toLowerCase().contains(
              q,
            );
            final amtMatch = amount.toStringAsFixed(2).contains(q) ||
                amount.toStringAsFixed(0).contains(q);
            final catMatch = (txLedger?.name ?? '').toLowerCase().contains(q);
            if (!noteMatch && !refMatch && !amtMatch && !catMatch) {
              return false;
            }
          }
          return true;
        }).toList()
          ..sort((a, b) => _sortNewestFirst
              ? b.transactionDate.compareTo(a.transactionDate)
              : a.transactionDate.compareTo(b.transactionDate));

        return DefaultTabController(
          length: 3,
          child: Scaffold(
            floatingActionButton: ledger.isArchived
                ? null
                : FloatingActionButton.extended(
                    onPressed: () => QuickEntrySheet.show(
                      context,
                      initialType: isIncome
                          ? TransactionType.income
                          : TransactionType.expense,
                      initialLedgerId: ledger.id,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: Text(isIncome ? 'Add Income' : 'Add Expense'),
                  ),
            appBar: AppBar(
              title: Text(ledger.name),
              actions: [
                IconButton(
                  tooltip: 'Edit Category',
                  onPressed: () => _showCategorySheet(
                    context,
                    referenceLedger: ledger,
                    isEditing: true,
                  ),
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
                            final limit = status.budgetAmountMinor;
                            final spent = status.actualSpentMinor;
                            final ratio = limit > 0
                                ? (spent / limit).clamp(0.0, 1.0)
                                : 0.0;
                            final pct = limit > 0
                                ? ((spent / limit) * 100).round()
                                : 0;
                            final isOver = status.overspentMinor > 0;
                            final barColor = isOver
                                ? const Color(0xFFEF4444)
                                : const Color(0xFF3B82F6);

                            return Container(
                              padding: const EdgeInsets.all(AppSpacing.md),
                              decoration: BoxDecoration(
                                color: const Color(0xFF141418),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                          child: LinearProgressIndicator(
                                            value: ratio,
                                            minHeight: 8,
                                            backgroundColor: Colors.white
                                                .withValues(alpha: 0.08),
                                            valueColor:
                                                AlwaysStoppedAnimation<Color>(
                                                  barColor,
                                                ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 10),
                                      Text(
                                        '$pct%',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            'Spent: ',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                          AmountDisplay(
                                            minorUnits: spent,
                                            currencyCode: currencyCode,
                                            size: AmountSize.small,
                                            tone: isOver
                                                ? AmountTone.expense
                                                : AmountTone.income,
                                          ),
                                        ],
                                      ),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            isOver
                                                ? 'Overspent: '
                                                : 'Remaining: ',
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                          ),
                                          AmountDisplay(
                                            minorUnits: isOver
                                                ? status.overspentMinor
                                                : status.remainingMinor,
                                            currencyCode: currencyCode,
                                            size: AmountSize.small,
                                            tone: AmountTone.neutral,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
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
                                  onPressed: () =>
                                      _showSetBudgetSheet(context, ledger),
                                  child: const Text('Set Budget'),
                                )
                              : null,
                        ),
                      ],
                    ],
                  ),
                ),
                const TabBar(
                  tabs: [
                    Tab(text: 'Transactions'),
                    Tab(text: 'Sub-Categories'),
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
                              AppSpacing.lg,
                              AppSpacing.lg,
                              AppSpacing.sm,
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    controller: _searchController,
                                    hint: 'Search amount, note, or category...',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                    ),
                                    onChanged: (value) =>
                                        setState(() => _searchQuery = value),
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.xs),
                                IconButton(
                                  tooltip: 'Filter & Sort',
                                  onPressed: () => _showFilterSheet(
                                    context,
                                    data.directSubLedgers,
                                  ),
                                  icon: Badge(
                                    isLabelVisible: _hasActiveFilters,
                                    child: Icon(
                                      Icons.tune_rounded,
                                      color: _hasActiveFilters
                                          ? theme.colorScheme.primary
                                          : null,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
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

                      // 2. Sub-Categories Tab
                      Builder(
                        builder: (context) {
                          final subQ = _subCategoryQuery.trim().toLowerCase();
                          final filteredSubs = subQ.isEmpty
                              ? data.directSubLedgers
                              : data.directSubLedgers
                                    .where(
                                      (s) =>
                                          s.name.toLowerCase().contains(subQ),
                                    )
                                    .toList();
                          return Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  AppSpacing.lg,
                                  AppSpacing.lg,
                                  AppSpacing.lg,
                                  AppSpacing.sm,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: AppTextField(
                                        controller:
                                            _subCategorySearchController,
                                        hint: 'Search sub-categories...',
                                        prefixIcon: const Icon(
                                          Icons.search_rounded,
                                        ),
                                        onChanged: (value) => setState(
                                          () => _subCategoryQuery = value,
                                        ),
                                      ),
                                    ),
                                    if (ledger.allowChildren &&
                                        !ledger.isArchived) ...[
                                      const SizedBox(width: AppSpacing.xs),
                                      IconButton.filled(
                                        tooltip: 'Add Sub-Category',
                                        onPressed: () => _showCategorySheet(
                                          context,
                                          referenceLedger: ledger,
                                        ),
                                        icon: const Icon(Icons.add_rounded),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              Expanded(
                                child: filteredSubs.isEmpty
                                    ? const AppEmptyState(
                                        icon: Icons.account_tree_outlined,
                                        title: 'No Sub-Categories',
                                        description:
                                            'Add sub-categories to organize your spending.',
                                      )
                                    : ListView(
                                        padding: const EdgeInsets.fromLTRB(
                                          AppSpacing.lg,
                                          0,
                                          AppSpacing.lg,
                                          AppSpacing.lg,
                                        ),
                                        children: [
                                for (
                                  var i = 0;
                                  i < filteredSubs.length;
                                  i++
                                ) ...[
                                  Builder(
                                    builder: (context) {
                                      final child = filteredSubs[i];
                                      final total =
                                          data.subLedgerTotalsMinor[child.id] ??
                                          0;
                                      final accent = Color(child.color);
                                      final emoji = LedgerIconCatalog.emojiFor(
                                        child.icon,
                                      );
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(14),
                                        onTap: () => context.push(
                                          '/ledgers/${child.id}',
                                        ),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 16,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF141418),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.06,
                                              ),
                                            ),
                                          ),
                                          child: IntrinsicHeight(
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 3,
                                                  decoration: BoxDecoration(
                                                    color: accent,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          2,
                                                        ),
                                                  ),
                                                ),
                                                const SizedBox(
                                                  width: AppSpacing.md,
                                                ),
                                                Text(
                                                  emoji,
                                                  style: const TextStyle(
                                                    fontSize: 20,
                                                  ),
                                                ),
                                                const SizedBox(
                                                  width: AppSpacing.sm,
                                                ),
                                                Expanded(
                                                  child: Text(
                                                    child.name,
                                                    style: theme
                                                        .textTheme
                                                        .titleSmall
                                                        ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                  ),
                                                ),
                                                AmountDisplay(
                                                  minorUnits: total,
                                                  currencyCode: currencyCode,
                                                  size: AmountSize.small,
                                                  tone: isIncome
                                                      ? AmountTone.income
                                                      : AmountTone.neutral,
                                                ),
                                                const SizedBox(width: 4),
                                                Icon(
                                                  Icons.chevron_right_rounded,
                                                  size: 18,
                                                  color: theme
                                                      .colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                  if (i < filteredSubs.length - 1)
                                    const SizedBox(height: 8),
                                ],
                                        ],
                                      ),
                              ),
                            ],
                          );
                        },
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
