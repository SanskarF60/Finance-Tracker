import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/data/local/csv_export_service.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_selector_sheet.dart';
import 'package:my_expense_book/features/reports/presentation/widgets/report_components.dart';
import 'package:share_plus/share_plus.dart';

class CsvExportScreen extends ConsumerStatefulWidget {
  const CsvExportScreen({this.shareOverride, this.tempDirOverride, super.key});

  final Future<void> Function(List<XFile> files, {String? subject})?
  shareOverride;
  final Directory? tempDirOverride;

  @override
  ConsumerState<CsvExportScreen> createState() => _CsvExportScreenState();
}

class _CsvExportScreenState extends ConsumerState<CsvExportScreen> {
  CsvExportType _exportType = CsvExportType.allTransactions;
  ReportDateRange _dateRange = ReportDateRange.thisMonth();
  String? _ledgerId;
  String? _accountId;
  TransactionType? _txType;
  BudgetPeriodType _budgetPeriodType = BudgetPeriodType.monthly;
  bool _isExporting = false;

  bool get _needsDateRange => _exportType != CsvExportType.allTransactions;

  Future<void> _pickAccount(FinanceState state) async {
    final chosen = await AppBottomSheet.show<String>(
      context,
      title: 'Select Account',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('All Accounts'),
            onTap: () => Navigator.of(context).pop(''),
          ),
          ...state.accounts.map(
            (a) => ListTile(
              title: Text(a.name),
              trailing: a.id == _accountId
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () => Navigator.of(context).pop(a.id),
            ),
          ),
        ],
      ),
    );
    if (chosen != null && mounted) {
      setState(() => _accountId = chosen.isEmpty ? null : chosen);
    }
  }

  Future<void> _pickLedger() async {
    final chosen = await LedgerSelectorSheet.show(
      context,
      selectedLedgerId: _ledgerId,
      title: 'Select Ledger',
    );
    if (chosen != null && mounted) {
      setState(() => _ledgerId = chosen.id);
    }
  }

  Future<void> _export(
    FinanceState state,
    Map<String, int> accountBalances,
  ) async {
    if (_isExporting) return;
    setState(() => _isExporting = true);
    try {
      final csv = CsvExportService.generateCsv(
        state: state,
        accountBalances: accountBalances,
        request: CsvExportRequest(
          type: _exportType,
          dateRange: _needsDateRange ? _dateRange : null,
          ledgerId:
              (_exportType == CsvExportType.ledgerHistory ||
                  _exportType == CsvExportType.filteredTransactions)
              ? _ledgerId
              : null,
          accountId:
              (_exportType == CsvExportType.accountHistory ||
                  _exportType == CsvExportType.filteredTransactions)
              ? _accountId
              : null,
          transactionType: _exportType == CsvExportType.filteredTransactions
              ? _txType
              : null,
          budgetPeriodType: _budgetPeriodType,
        ),
      );
      final ts = DateTime.now().toUtc().millisecondsSinceEpoch;
      final fileName = '${_exportType.name}_$ts.csv';
      await const CsvExportService().exportAndShare(
        csvContent: csv,
        fileName: fileName,
        shareOverride: widget.shareOverride,
        tempDirOverride: widget.tempDirOverride,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Prepared $fileName for sharing.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('CSV export failed: $e')));
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final financeAsync = ref.watch(financeStateProvider);
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Export CSV')),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => AppErrorState(
          title: 'Failed to load data',
          message: '$err',
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final accountBalances = ref.watch(accountBalancesProvider);
          final selectedAccount = _accountId != null
              ? state.accounts.cast<Account?>().firstWhere(
                  (a) => a?.id == _accountId,
                  orElse: () => null,
                )
              : null;
          final selectedLedger = _ledgerId != null
              ? state.ledgerTree.byId(_ledgerId!)
              : null;

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            children: [
              Card(
                margin: EdgeInsets.zero,
                color: colorScheme.surfaceContainerLow,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Text(
                    'Generates standard UTF-8 CSV locally with formula-injection protection. '
                    'Nothing is uploaded automatically.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                'Export Type',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xs,
                children: [
                  for (final type in CsvExportType.values)
                    ChoiceChip(
                      label: Text(type.label),
                      selected: _exportType == type,
                      onSelected: (_) => setState(() => _exportType = type),
                    ),
                ],
              ),
              if (_needsDateRange) ...[
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'Date Range',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                ReportDateRangeSelector(
                  selectedRange: _dateRange,
                  onChanged: (next) => setState(() => _dateRange = next),
                ),
              ],
              if (_exportType == CsvExportType.ledgerHistory ||
                  _exportType == CsvExportType.filteredTransactions) ...[
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'Ledger (optional)',
                  valueText: selectedLedger?.name,
                  placeholder: 'All Ledgers',
                  leadingIcon: Icons.account_tree_outlined,
                  onTap: _pickLedger,
                ),
              ],
              if (_exportType == CsvExportType.accountHistory ||
                  _exportType == CsvExportType.filteredTransactions) ...[
                const SizedBox(height: AppSpacing.md),
                AppSelectorField(
                  label: 'Account (optional)',
                  valueText: selectedAccount?.name,
                  placeholder: 'All Accounts',
                  leadingIcon: Icons.account_balance_wallet_outlined,
                  onTap: () => _pickAccount(state),
                ),
              ],
              if (_exportType == CsvExportType.filteredTransactions) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    ChoiceChip(
                      label: const Text('All Types'),
                      selected: _txType == null,
                      onSelected: (_) => setState(() => _txType = null),
                    ),
                    for (final t in [
                      TransactionType.expense,
                      TransactionType.income,
                      TransactionType.transfer,
                    ])
                      ChoiceChip(
                        label: Text(t.name.toUpperCase()),
                        selected: _txType == t,
                        onSelected: (_) => setState(() => _txType = t),
                      ),
                  ],
                ),
              ],
              if (_exportType == CsvExportType.budgetVsActual) ...[
                const SizedBox(height: AppSpacing.md),
                Wrap(
                  spacing: AppSpacing.xs,
                  children: [
                    for (final pt in BudgetPeriodType.values)
                      ChoiceChip(
                        label: Text(pt.name.toUpperCase()),
                        selected: _budgetPeriodType == pt,
                        onSelected: (_) =>
                            setState(() => _budgetPeriodType = pt),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: AppSpacing.xl),
              AppPrimaryButton(
                label: 'Export & Share CSV',
                isFullWidth: true,
                isLoading: _isExporting,
                onPressed: () => _export(state, accountBalances),
              ),
            ],
          );
        },
      ),
    );
  }
}
