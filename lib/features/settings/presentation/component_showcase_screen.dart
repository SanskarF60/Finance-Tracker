import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/app/theme/theme_provider.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';

/// Development-only screen showcasing all design tokens and reusable widgets.
class ComponentShowcaseScreen extends ConsumerStatefulWidget {
  const ComponentShowcaseScreen({super.key});

  @override
  ConsumerState<ComponentShowcaseScreen> createState() =>
      _ComponentShowcaseScreenState();
}

class _ComponentShowcaseScreenState
    extends ConsumerState<ComponentShowcaseScreen> {
  String _selectedType = 'expense';

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final semantic = context.semanticColors;
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Component Showcase (Dev)')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.lg),
        children: [
          const _SectionHeader('Theme Mode'),
          AppSegmentedSelector<ThemeMode>(
            options: const [
              AppSegmentOption(value: ThemeMode.system, label: 'System'),
              AppSegmentOption(value: ThemeMode.light, label: 'Light'),
              AppSegmentOption(value: ThemeMode.dark, label: 'Dark'),
            ],
            selected: themeMode,
            onChanged: (mode) =>
                ref.read(themeModeProvider.notifier).setThemeMode(mode),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Color Tokens'),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              _ColorSwatchChip(label: 'Primary', color: colorScheme.primary),
              _ColorSwatchChip(label: 'Income', color: semantic.income),
              _ColorSwatchChip(label: 'Expense', color: semantic.expense),
              _ColorSwatchChip(label: 'Warning', color: semantic.warning),
              _ColorSwatchChip(label: 'Transfer', color: semantic.transfer),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Buttons'),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              AppPrimaryButton(
                label: 'Save Entry',
                icon: Icons.check_rounded,
                onPressed: () {},
              ),
              AppSecondaryButton(label: 'Cancel', onPressed: () {}),
              const AppPrimaryButton(
                label: 'Saving...',
                isLoading: true,
                onPressed: null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Financial Summary Cards'),
          const Row(
            children: [
              Expanded(
                child: FinancialSummaryCard(
                  title: 'Income',
                  minorUnits: 540000,
                  tone: AmountTone.income,
                  icon: Icons.trending_up_rounded,
                  subtitle: 'This month',
                ),
              ),
              SizedBox(width: AppSpacing.md),
              Expanded(
                child: FinancialSummaryCard(
                  title: 'Expenses',
                  minorUnits: 215075,
                  tone: AmountTone.expense,
                  icon: Icons.trending_down_rounded,
                  subtitle: 'This month',
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Status Indicators'),
          const Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              AppStatusBadge(label: 'Active', tone: StatusTone.primary),
              AppStatusBadge(label: 'On Track', tone: StatusTone.income),
              AppStatusBadge(label: 'Near Limit', tone: StatusTone.warning),
              AppStatusBadge(label: 'Overspent', tone: StatusTone.expense),
              AppStatusBadge(label: 'Archived', tone: StatusTone.neutral),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Budget Progress Bars'),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  BudgetProgressBar(
                    label: 'Groceries (Normal)',
                    spentMinor: 25000,
                    limitMinor: 50000,
                  ),
                  SizedBox(height: AppSpacing.lg),
                  BudgetProgressBar(
                    label: 'Dining Out (Warning)',
                    spentMinor: 17000,
                    limitMinor: 20000,
                  ),
                  SizedBox(height: AppSpacing.lg),
                  BudgetProgressBar(
                    label: 'Travel (Overspent)',
                    spentMinor: 67500,
                    limitMinor: 50000,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Hierarchical Ledgers'),
          Card(
            child: Column(
              children: [
                LedgerListTile(
                  name: 'Operating Expenses',
                  subtitle: 'Parent ledger • 3 sub-ledgers',
                  minorUnits: 145000,
                  tone: AmountTone.expense,
                  hasChildren: true,
                  isExpanded: true,
                  onTap: () {},
                ),
                const Divider(),
                LedgerListTile(
                  name: 'Office Supplies',
                  subtitle: 'Sub-ledger',
                  minorUnits: 32000,
                  tone: AmountTone.expense,
                  depth: 1,
                  icon: Icons.subdirectory_arrow_right_rounded,
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Transactions'),
          Card(
            child: Column(
              children: [
                TransactionListTile(
                  title: 'Client Retainer',
                  subtitle: 'Checking • Today',
                  minorUnits: 250000,
                  kind: TransactionKind.income,
                  onTap: () {},
                ),
                const Divider(),
                TransactionListTile(
                  title: 'Cloud Hosting',
                  subtitle: 'Business Card • Yesterday',
                  minorUnits: 4999,
                  kind: TransactionKind.expense,
                  onTap: () {},
                ),
                const Divider(),
                TransactionListTile(
                  title: 'Reserve Transfer',
                  subtitle: 'Checking → Savings',
                  minorUnits: 50000,
                  kind: TransactionKind.transfer,
                  onTap: () {},
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Form Inputs & Selectors'),
          AppSegmentedSelector<String>(
            options: const [
              AppSegmentOption(value: 'expense', label: 'Expense'),
              AppSegmentOption(value: 'income', label: 'Income'),
              AppSegmentOption(value: 'transfer', label: 'Transfer'),
            ],
            selected: _selectedType,
            onChanged: (value) => setState(() => _selectedType = value),
          ),
          const SizedBox(height: AppSpacing.md),
          const AppTextField(
            label: 'Note',
            hint: 'Coffee with client',
            prefixIcon: Icon(Icons.notes_rounded),
          ),
          const SizedBox(height: AppSpacing.md),
          AppSelectorField(
            label: 'Account',
            valueText: 'Main Checking',
            leadingIcon: Icons.account_balance_outlined,
            onTap: () {},
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Dialogs & Bottom Sheets'),
          Wrap(
            spacing: AppSpacing.md,
            runSpacing: AppSpacing.sm,
            children: [
              AppSecondaryButton(
                label: 'Open Dialog',
                onPressed: () {
                  AppConfirmationDialog.show(
                    context,
                    title: 'Delete Entry?',
                    message: 'This action cannot be undone.',
                    confirmLabel: 'Delete',
                    isDestructive: true,
                  );
                },
              ),
              AppSecondaryButton(
                label: 'Open Bottom Sheet',
                onPressed: () {
                  AppBottomSheet.show<void>(
                    context,
                    title: 'Quick Sheet',
                    child: const Text('Reusable bottom sheet content.'),
                    footer: AppPrimaryButton(
                      label: 'Done',
                      isFullWidth: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Skeleton Loading'),
          const Card(
            child: Column(
              children: [
                AppSkeletonListTile(),
                Divider(),
                AppSkeletonListTile(),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          const _SectionHeader('Empty & Error States'),
          Card(
            child: AppEmptyState(
              title: 'No Transactions Yet',
              description: 'Tap Add to record your first entry.',
              actionLabel: 'Add Entry',
              onAction: () {},
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Card(
            child: AppErrorState(
              title: 'Could Not Load Book',
              message: 'The local file could not be read.',
              onRetry: () {},
            ),
          ),
          const SizedBox(height: AppSpacing.xxl),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(title, style: Theme.of(context).textTheme.titleMedium),
    );
  }
}

class _ColorSwatchChip extends StatelessWidget {
  const _ColorSwatchChip({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: CircleAvatar(backgroundColor: color),
      label: Text(label),
    );
  }
}
