import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_tree_view_model.dart';

/// Sentinel result returned when user chooses "None (Top-Level)" in
/// [LedgerSelectorSheet.showParentPicker].
class LedgerSelectionResult {
  const LedgerSelectionResult._({this.ledger, this.cleared = false});

  const LedgerSelectionResult.selected(Ledger ledger) : this._(ledger: ledger);

  const LedgerSelectionResult.none() : this._(cleared: true);

  final Ledger? ledger;
  final bool cleared;
}

/// Modal ledger selector with search, recently used ledgers, and
/// hierarchical or flat browsing.
class LedgerSelectorSheet extends ConsumerStatefulWidget {
  const LedgerSelectorSheet({
    this.typeFilter,
    this.excludedIds = const {},
    this.requireAllowChildren = false,
    this.allowNone = false,
    this.selectedLedgerId,
    super.key,
  });

  final LedgerType? typeFilter;
  final Set<String> excludedIds;
  final bool requireAllowChildren;
  final bool allowNone;
  final String? selectedLedgerId;

  /// Opens a ledger selector modal sheet. Returns the selected [Ledger] or
  /// `null` if dismissed.
  static Future<Ledger?> show(
    BuildContext context, {
    String title = 'Select Ledger',
    LedgerType? typeFilter,
    String? selectedLedgerId,
  }) async {
    final result = await AppBottomSheet.show<LedgerSelectionResult>(
      context,
      title: title,
      child: LedgerSelectorSheet(
        typeFilter: typeFilter,
        selectedLedgerId: selectedLedgerId,
      ),
    );
    return result?.ledger;
  }

  /// Opens a parent-ledger selector supporting "None (Top-Level)" and
  /// excluding cycles / restricted ledgers.
  static Future<LedgerSelectionResult?> showParentPicker(
    BuildContext context, {
    required LedgerType typeFilter,
    required Set<String> excludedIds,
    String? selectedParentId,
  }) {
    return AppBottomSheet.show<LedgerSelectionResult>(
      context,
      title: 'Select Parent Ledger',
      child: LedgerSelectorSheet(
        typeFilter: typeFilter,
        excludedIds: excludedIds,
        requireAllowChildren: true,
        allowNone: true,
        selectedLedgerId: selectedParentId,
      ),
    );
  }

  @override
  ConsumerState<LedgerSelectorSheet> createState() =>
      _LedgerSelectorSheetState();
}

class _LedgerSelectorSheetState extends ConsumerState<LedgerSelectorSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _isSelectable(Ledger ledger) {
    if (ledger.isArchived) return false;
    if (widget.typeFilter != null && ledger.type != widget.typeFilter) {
      return false;
    }
    if (widget.excludedIds.contains(ledger.id)) return false;
    if (widget.requireAllowChildren && !ledger.allowChildren) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(financeStateProvider).asData?.value;
    if (state == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final tree = state.ledgerTree;
    final recents = LedgerTreeViewModel.recentLedgers(
      transactionsDesc: state.transactionIndex.byDateDesc,
      tree: tree,
      typeFilter: widget.typeFilter,
    ).where(_isSelectable).toList();

    final flatNodes = LedgerTreeViewModel.buildFlatList(
      ledgers: state.ledgers,
      tree: tree,
      typeFilter: widget.typeFilter,
      showArchived: false,
      query: _query,
    ).where((node) => _isSelectable(node.ledger)).toList();

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppTextField(
          controller: _searchController,
          hint: 'Search ledgers...',
          prefixIcon: const Icon(Icons.search_rounded),
          onChanged: (value) => setState(() => _query = value),
        ),
        if (widget.allowNone) ...[
          const SizedBox(height: AppSpacing.sm),
          ListTile(
            leading: const Icon(Icons.layers_clear_outlined),
            title: const Text('None (Top-Level Ledger)'),
            trailing: widget.selectedLedgerId == null
                ? Icon(
                    Icons.check_rounded,
                    color: Theme.of(context).colorScheme.primary,
                  )
                : null,
            onTap: () =>
                Navigator.of(context).pop(const LedgerSelectionResult.none()),
          ),
          const Divider(),
        ],
        if (_query.trim().isEmpty && recents.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Text('Recently Used', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xs,
            children: recents
                .map(
                  (ledger) => ActionChip(
                    avatar: Icon(
                      LedgerIconCatalog.resolve(ledger.icon),
                      size: AppIconSizes.xs,
                      color: Color(ledger.color),
                    ),
                    label: Text(ledger.name),
                    onPressed: () => Navigator.of(
                      context,
                    ).pop(LedgerSelectionResult.selected(ledger)),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(),
        ],
        if (flatNodes.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: AppEmptyState(
              icon: Icons.search_off_rounded,
              title: 'No Matching Ledgers',
              description: 'Try a different search or create a new ledger.',
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: flatNodes.length,
            separatorBuilder: (_, _) => const Divider(),
            itemBuilder: (context, index) {
              final node = flatNodes[index];
              final ledger = node.ledger;
              final isSelected = ledger.id == widget.selectedLedgerId;

              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: Color(ledger.color).withValues(alpha: 0.14),
                  child: Icon(
                    LedgerIconCatalog.resolve(ledger.icon),
                    size: AppIconSizes.sm,
                    color: Color(ledger.color),
                  ),
                ),
                title: Text(ledger.name),
                subtitle: ledger.parentId != null
                    ? Text(node.breadcrumb)
                    : null,
                trailing: isSelected
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () => Navigator.of(
                  context,
                ).pop(LedgerSelectionResult.selected(ledger)),
              );
            },
          ),
      ],
    );
  }
}
