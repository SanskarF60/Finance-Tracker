import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/services/report_calculator.dart';

/// Reusable date range selector enforcing one consistent [ReportDateRange]
/// filtering policy across all report screens.
class ReportDateRangeSelector extends StatelessWidget {
  const ReportDateRangeSelector({
    required this.selectedRange,
    required this.onChanged,
    super.key,
  });

  final ReportDateRange selectedRange;
  final ValueChanged<ReportDateRange> onChanged;

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(now.year + 5),
      initialDateRange: DateTimeRange(
        start: selectedRange.startUtc.toLocal(),
        end: selectedRange.endUtc.toLocal(),
      ),
    );
    if (picked != null) {
      onChanged(ReportDateRange.custom(picked.start, picked.end));
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = <ReportDateRange>[
      ReportDateRange.thisMonth(),
      ReportDateRange.lastMonth(),
      ReportDateRange.last3Months(),
      ReportDateRange.thisYear(),
    ];

    return SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final preset in presets) ...[
            ChoiceChip(
              label: Text(preset.label),
              selected: selectedRange.label == preset.label,
              onSelected: (_) => onChanged(preset),
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          ActionChip(
            avatar: const Icon(Icons.date_range_outlined, size: 16),
            label: Text(
              presets.any((p) => p.label == selectedRange.label)
                  ? 'Custom'
                  : selectedRange.label,
            ),
            onPressed: () => _pickCustomRange(context),
          ),
        ],
      ),
    );
  }
}

/// Reusable summary metric card for report KPIs.
class ReportSummaryCard extends StatelessWidget {
  const ReportSummaryCard({
    required this.label,
    required this.minorUnits,
    required this.currencyCode,
    this.tone = AmountTone.neutral,
    this.showSign = false,
    super.key,
  });

  final String label;
  final int minorUnits;
  final String currencyCode;
  final AmountTone tone;
  final bool showSign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xs),
            AmountDisplay(
              minorUnits: minorUnits,
              currencyCode: currencyCode,
              tone: tone,
              size: AmountSize.medium,
              showSign: showSign,
            ),
          ],
        ),
      ),
    );
  }
}

/// Reusable titled container for report charts and visual breakdowns.
class ReportChartContainer extends StatelessWidget {
  const ReportChartContainer({
    required this.title,
    required this.child,
    this.subtitle,
    super.key,
  });

  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 2),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.md),
            child,
          ],
        ),
      ),
    );
  }
}

class ReportTableRowData {
  const ReportTableRowData({required this.label, required this.cells});

  final String label;
  final List<String> cells;
}

/// Reusable structured financial table with header, rows, and optional footer.
class ReportFinancialTable extends StatelessWidget {
  const ReportFinancialTable({
    required this.headers,
    required this.rows,
    this.footerRow,
    super.key,
  });

  final List<String> headers;
  final List<ReportTableRowData> rows;
  final ReportTableRowData? footerRow;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            color: colorScheme.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              children: [
                for (var i = 0; i < headers.length; i++)
                  Expanded(
                    flex: i == 0 ? 2 : 1,
                    child: Text(
                      headers[i],
                      textAlign: i == 0 ? TextAlign.start : TextAlign.end,
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (var i = 0; i < rows.length; i++) ...[
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      rows[i].label,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  for (final cell in rows[i].cells)
                    Expanded(
                      child: Text(
                        cell,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
          if (footerRow != null) ...[
            const Divider(height: 1),
            Container(
              color: colorScheme.surfaceContainerLow,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      footerRow!.label,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  for (final cell in footerRow!.cells)
                    Expanded(
                      child: Text(
                        cell,
                        textAlign: TextAlign.end,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ReportDrillDownItem {
  const ReportDrillDownItem({
    required this.title,
    required this.amountMinor,
    required this.currencyCode,
    this.subtitle,
    this.tone = AmountTone.neutral,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final int amountMinor;
  final String currencyCode;
  final AmountTone tone;
  final VoidCallback? onTap;
}

/// Reusable drill-down list for report line items.
class ReportDrillDownList extends StatelessWidget {
  const ReportDrillDownList({
    required this.title,
    required this.items,
    this.emptyText = 'No items in this section.',
    super.key,
  });

  final String title;
  final List<ReportDrillDownItem> items;
  final String emptyText;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        if (items.isEmpty)
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Text(emptyText),
            ),
          )
        else
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < items.length; i++) ...[
                  if (i > 0) const Divider(height: 1),
                  ListTile(
                    title: Text(items[i].title),
                    subtitle: items[i].subtitle != null
                        ? Text(items[i].subtitle!)
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AmountDisplay(
                          minorUnits: items[i].amountMinor,
                          currencyCode: items[i].currencyCode,
                          tone: items[i].tone,
                          size: AmountSize.small,
                        ),
                        if (items[i].onTap != null) ...[
                          const SizedBox(width: AppSpacing.xs),
                          const Icon(Icons.chevron_right_rounded, size: 18),
                        ],
                      ],
                    ),
                    onTap: items[i].onTap,
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// Reusable empty state for reports with no matching data.
class ReportEmptyState extends StatelessWidget {
  const ReportEmptyState({
    required this.title,
    required this.description,
    this.onResetRange,
    super.key,
  });

  final String title;
  final String description;
  final VoidCallback? onResetRange;

  @override
  Widget build(BuildContext context) {
    return AppEmptyState(
      icon: Icons.bar_chart_rounded,
      title: title,
      description: description,
      actionLabel: onResetRange != null ? 'Reset Date Range' : null,
      onAction: onResetRange,
    );
  }
}
