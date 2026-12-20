import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';
import 'package:my_expense_book/domain/services/domain_rules.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/domain/value_objects/domain_validation.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_breadcrumbs.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:uuid/uuid.dart';

/// Screen for creating a main ledger, creating a sub-ledger, or editing an
/// existing ledger.
class LedgerFormScreen extends ConsumerStatefulWidget {
  const LedgerFormScreen({
    this.ledgerId,
    this.initialParentId,
    this.initialType = LedgerType.expense,
    super.key,
  });

  final String? ledgerId;
  final String? initialParentId;
  final LedgerType initialType;

  @override
  ConsumerState<LedgerFormScreen> createState() => _LedgerFormScreenState();
}

class _LedgerFormScreenState extends ConsumerState<LedgerFormScreen> {
  final TextEditingController _nameController = TextEditingController();
  bool _initialized = false;
  bool _isSaving = false;

  late LedgerType _type;
  String? _parentId;
  String _iconKey = 'folder';
  int _colorValue = LedgerIconCatalog.paletteColors.first;
  bool _allowChildren = true;
  String? _nameError;
  String? _formError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _initFromState(FinanceState state) {
    if (_initialized) return;
    _initialized = true;

    final existing = widget.ledgerId != null
        ? state.ledgerTree.byId(widget.ledgerId!)
        : null;

    if (existing != null) {
      _nameController.text = existing.name;
      _type = existing.type;
      _parentId = existing.parentId;
      _iconKey = existing.icon;
      _colorValue = existing.color;
      _allowChildren = existing.allowChildren;
      return;
    }

    _parentId = widget.initialParentId;
    if (_parentId != null) {
      final parent = state.ledgerTree.byId(_parentId!);
      _type = parent?.type ?? widget.initialType;
      _colorValue = parent?.color ?? LedgerIconCatalog.paletteColors.first;
    } else {
      _type = widget.initialType;
    }
  }

  Future<void> _pickParent(FinanceState state, Ledger? existing) async {
    final excluded = <String>{
      if (existing != null) ...[
        existing.id,
        for (final desc in state.ledgerTree.descendantsOf(existing.id)) desc.id,
      ],
    };

    final result = await LedgerSelectorSheet.showParentPicker(
      context,
      typeFilter: _type,
      excludedIds: excluded,
      selectedParentId: _parentId,
    );
    if (result == null || !mounted) return;

    setState(() {
      _formError = null;
      if (result.cleared) {
        _parentId = null;
      } else if (result.ledger != null) {
        _parentId = result.ledger!.id;
        _type = result.ledger!.type;
      }
    });
  }

  Future<void> _submit(FinanceState state, Ledger? existing) async {
    final name = _nameController.text.trim();
    setState(() {
      _nameError = name.isEmpty ? 'Category name is required.' : null;
      _formError = null;
    });
    if (_nameError != null) return;

    if (existing != null &&
        !_allowChildren &&
        state.ledgerTree.childrenOf(existing.id).isNotEmpty) {
      setState(() {
        _formError =
            'Cannot disable sub-categories while child sub-categories exist.';
      });
      return;
    }

    setState(() => _isSaving = true);
    try {
      final now = DateTime.now().toUtc();
      final candidate = existing != null
          ? existing.copyWith(
              name: name,
              parentId: _parentId,
              clearParentId: _parentId == null,
              type: _type,
              icon: _iconKey,
              color: _colorValue,
              allowChildren: _allowChildren,
              updatedAt: now,
            )
          : Ledger(
              id: const Uuid().v4(),
              name: name,
              parentId: _parentId,
              type: _type,
              icon: _iconKey,
              color: _colorValue,
              allowChildren: _allowChildren,
              sortOrder: state.ledgerTree.childrenOf(_parentId).length,
              createdAt: now,
              updatedAt: now,
            );

      final updatedList = [
        for (final l in state.ledgers)
          if (l.id != candidate.id) l,
        candidate,
      ];
      LedgerHierarchyRules.validateAll(updatedList);

      await ref.read(financeStateProvider.notifier).saveLedger(candidate);
      if (mounted) {
        final router = GoRouter.of(context);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (router.canPop()) router.pop();
        });
      }
    } on DomainValidationException catch (e) {
      if (mounted) {
        setState(() => _formError = e.message);
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _toggleArchive(Ledger existing) async {
    final nextArchived = !existing.isArchived;
    final confirmed = await AppConfirmationDialog.show(
      context,
      title: nextArchived ? 'Archive Category?' : 'Restore Category?',
      message: nextArchived
          ? 'Archived categories are hidden from active selectors.'
          : 'This category will be active again.',
      confirmLabel: nextArchived ? 'Archive' : 'Restore',
    );
    if (!confirmed || !mounted) return;

    await ref
        .read(financeStateProvider.notifier)
        .saveLedger(
          existing.copyWith(
            isArchived: nextArchived,
            updatedAt: DateTime.now().toUtc(),
          ),
        );
    if (mounted) {
      final router = GoRouter.of(context);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (router.canPop()) router.pop();
      });
    }
  }

  Future<void> _deleteLedger(FinanceState state, Ledger existing) async {
    final hasChildren = state.ledgerTree.childrenOf(existing.id).isNotEmpty;
    final hasTransactions = state.transactionIndex
        .byLedger(existing.id)
        .isNotEmpty;
    final hasBudgets = state.budgets.any((b) => b.ledgerId == existing.id);

    if (hasChildren || hasTransactions || hasBudgets) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Cannot Delete Category'),
          content: const Text(
            'This category has sub-categories or financial history. Archive it instead to preserve records.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await AppConfirmationDialog.show(
      context,
      title: 'Delete Category?',
      message: 'Permanently delete "${existing.name}"?',
      confirmLabel: 'Delete',
      isDestructive: true,
    );
    if (!confirmed || !mounted) return;

    final router = GoRouter.of(context);
    try {
      await ref.read(financeStateProvider.notifier).deleteLedger(existing.id);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (router.canPop()) router.pop();
      });
    } on DomainValidationException catch (e) {
      if (mounted) {
        setState(() => _formError = e.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);

    return financeAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        appBar: AppBar(title: const Text('Category')),
        body: AppErrorState(
          title: 'Error Loading Category',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
      ),
      data: (state) {
        _initFromState(state);
        final existing = widget.ledgerId != null
            ? state.ledgerTree.byId(widget.ledgerId!)
            : null;
        final isEditing = existing != null;
        final isSubLedgerMode = !isEditing && widget.initialParentId != null;

        final parentLedger = _parentId != null
            ? state.ledgerTree.byId(_parentId!)
            : null;
        final parentChain = parentLedger == null
            ? const <Ledger>[]
            : [
                ...state.ledgerTree.ancestorsOf(parentLedger.id).reversed,
                parentLedger,
              ];

        final title = isEditing
            ? 'Edit Category'
            : (isSubLedgerMode || _parentId != null)
            ? 'New Sub-Category'
            : 'New Main Category';

        final hasChildren =
            isEditing && state.ledgerTree.childrenOf(existing.id).isNotEmpty;

        return Scaffold(
          appBar: AppBar(
            title: Text(title),
            actions: [
              if (isEditing) ...[
                IconButton(
                  tooltip: existing.isArchived
                      ? 'Restore Category'
                      : 'Archive Category',
                  onPressed: () => _toggleArchive(existing),
                  icon: Icon(
                    existing.isArchived
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                  ),
                ),
                IconButton(
                  tooltip: 'Delete Category',
                  onPressed: () => _deleteLedger(state, existing),
                  icon: const Icon(Icons.delete_outline_rounded),
                ),
              ],
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              if (_formError != null) ...[
                AppStatusBadge(
                  label: _formError!,
                  tone: StatusTone.expense,
                  icon: Icons.error_outline_rounded,
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              if (parentChain.isNotEmpty) ...[
                Text(
                  'Parent Path',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                const SizedBox(height: AppSpacing.xs),
                LedgerBreadcrumbs(chain: parentChain),
                const SizedBox(height: AppSpacing.md),
              ],
              AppTextField(
                controller: _nameController,
                label: 'Category Name',
                hint: 'e.g. Groceries, Consulting',
                errorText: _nameError,
                enabled: !_isSaving,
              ),
              const SizedBox(height: AppSpacing.md),
              if (!isEditing && !isSubLedgerMode) ...[
                AppSegmentedSelector<LedgerType>(
                  options: const [
                    AppSegmentOption(
                      value: LedgerType.expense,
                      label: 'Expense',
                    ),
                    AppSegmentOption(value: LedgerType.income, label: 'Income'),
                  ],
                  selected: _type,
                  onChanged: (nextType) {
                    setState(() {
                      _type = nextType;
                      _parentId = null;
                    });
                  },
                ),
                const SizedBox(height: AppSpacing.md),
              ],
              AppSelectorField(
                label: 'Parent Category',
                valueText: parentLedger?.name ?? 'None (Top-Level)',
                leadingIcon: Icons.account_tree_outlined,
                enabled: !_isSaving && !hasChildren || !_isSaving,
                onTap: () => _pickParent(state, existing),
              ),
              const SizedBox(height: AppSpacing.md),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Allow Sub-Categories'),
                subtitle: const Text(
                  'When disabled, sub-categories cannot be created under this category.',
                ),
                value: _allowChildren,
                onChanged: _isSaving
                    ? null
                    : (val) => setState(() => _allowChildren = val),
              ),
              const SizedBox(height: AppSpacing.md),
              Text('Emoji', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.sm),
              TextFormField(
                initialValue: LedgerIconCatalog.emojiFor(_iconKey),
                enabled: !_isSaving,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 32),
                decoration: InputDecoration(
                  hintText: 'Tap to pick emoji from keyboard',
                  hintStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: const Color(0xFF1A1A1D),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                onChanged: (value) {
                  final trimmed = value.trim();
                  if (trimmed.isNotEmpty) {
                    setState(() => _iconKey = trimmed.characters.first);
                  }
                },
              ),
              const SizedBox(height: AppSpacing.lg),
              Text('Color', style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.sm,
                runSpacing: AppSpacing.sm,
                children: LedgerIconCatalog.paletteColors.map((hex) {
                  final selected = hex == _colorValue;
                  return GestureDetector(
                    onTap: () => setState(() => _colorValue = hex),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(hex),
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(
                                color: Theme.of(context).colorScheme.onSurface,
                                width: 2.5,
                              )
                            : null,
                      ),
                      child: selected
                          ? const Icon(
                              Icons.check_rounded,
                              size: 18,
                              color: Colors.white,
                            )
                          : null,
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: isEditing ? 'Update Category' : 'Create Category',
                isFullWidth: true,
                isLoading: _isSaving,
                onPressed: () => _submit(state, existing),
              ),
            ],
          ),
        );
      },
    );
  }
}
