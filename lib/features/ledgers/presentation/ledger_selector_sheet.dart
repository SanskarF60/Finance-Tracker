import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_form_screen.dart';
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
    String title = 'Select Category',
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
      title: 'Select Parent Category',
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

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.65,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _searchController,
            hint: 'Search categories...',
            prefixIcon: const Icon(Icons.search_rounded),
            onChanged: (value) => setState(() => _query = value),
          ),
          const SizedBox(height: AppSpacing.sm),
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (widget.allowNone) ...[
                    const SizedBox(height: AppSpacing.sm),
                    ListTile(
                      leading: const Icon(Icons.layers_clear_outlined),
                      title: const Text('None (Top-Level Category)'),
                      trailing: widget.selectedLedgerId == null
                          ? Icon(
                              Icons.check_rounded,
                              color: Theme.of(context).colorScheme.primary,
                            )
                          : null,
                      onTap: () => Navigator.of(
                        context,
                      ).pop(const LedgerSelectionResult.none()),
                    ),
                    const Divider(),
                  ],
                  if (_query.trim().isEmpty && recents.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'Recently Used',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.xs,
                      runSpacing: AppSpacing.xs,
                      children: recents
                          .map(
                            (ledger) => ActionChip(
                              avatar: Text(
                                LedgerIconCatalog.emojiFor(ledger.icon),
                                style: const TextStyle(fontSize: 16),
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
                        title: 'No Matching Categories',
                        description:
                            'Try a different search or create a new category.',
                      ),
                    )
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: flatNodes.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final node = flatNodes[index];
                        final ledger = node.ledger;
                        final isSelected = ledger.id == widget.selectedLedgerId;

                        return Container(
                          decoration: BoxDecoration(
                            color: isSelected
                                ? Color(ledger.color).withValues(alpha: 0.14)
                                : const Color(0xFF1A1A1D),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isSelected
                                  ? Color(ledger.color).withValues(alpha: 0.5)
                                  : Colors.white.withValues(alpha: 0.06),
                            ),
                          ),
                          child: ListTile(
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            leading: Text(
                              LedgerIconCatalog.emojiFor(ledger.icon),
                              style: const TextStyle(fontSize: 24),
                            ),
                            title: Text(
                              ledger.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: ledger.parentId != null
                                ? Text(node.breadcrumb)
                                : null,
                            trailing: isSelected
                                ? Icon(
                                    Icons.check_circle_rounded,
                                    color: Color(ledger.color),
                                  )
                                : null,
                            onTap: () => Navigator.of(
                              context,
                            ).pop(LedgerSelectionResult.selected(ledger)),
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
              ),
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => LedgerFormScreen(
                      initialType: widget.typeFilter ?? LedgerType.expense,
                    ),
                  ),
                );
              },
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Category'),
            ),
          ),
        ],
      ),
    );
  }
}
