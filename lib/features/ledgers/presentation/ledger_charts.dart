import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_detail_view_model.dart';

/// Real-data breakdown and monthly trend charts for [LedgerDetailScreen].
class LedgerChartsPanel extends StatelessWidget {
  const LedgerChartsPanel({
    required this.breakdownBars,
    required this.monthlyTrend,
    required this.currencyCode,
    this.isIncome = false,
    super.key,
  });

  final List<LedgerBreakdownBar> breakdownBars;
  final List<LedgerMonthlyPoint> monthlyTrend;
  final String currencyCode;
  final bool isIncome;

  @override
  Widget build(BuildContext context) {
    if (breakdownBars.isEmpty && monthlyTrend.isEmpty) {
      return const AppEmptyState(
        icon: Icons.bar_chart_rounded,
        title: 'No Chart Data Yet',
        description:
            'Charts will populate automatically from recorded transactions.',
      );
    }

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxMonthly = monthlyTrend.fold<int>(
      0,
      (maxVal, item) => item.amountMinor > maxVal ? item.amountMinor : maxVal,
    );

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        if (breakdownBars.isNotEmpty) ...[
          Text('Sub-Ledger Breakdown', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  for (var i = 0; i < breakdownBars.length; i++) ...[
                    if (i > 0) const SizedBox(height: AppSpacing.md),
                    _BreakdownBarRow(
                      bar: breakdownBars[i],
                      currencyCode: currencyCode,
                      isIncome: isIncome,
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
        if (monthlyTrend.isNotEmpty) ...[
          Text('Monthly Trend', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: SizedBox(
                height: 160,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final point in monthlyTrend)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.xs,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              AmountDisplay(
                                minorUnits: point.amountMinor,
                                currencyCode: currencyCode,
                                size: AmountSize.small,
                                tone: isIncome
                                    ? AmountTone.income
                                    : AmountTone.expense,
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.bottomCenter,
                                  child: FractionallySizedBox(
                                    heightFactor: maxMonthly <= 0
                                        ? 0
                                        : (point.amountMinor / maxMonthly)
                                              .clamp(0.08, 1.0),
                                    child: Container(
                                      width: 24,
                                      decoration: BoxDecoration(
                                        color: isIncome
                                            ? context.semanticColors.income
                                            : colorScheme.primary,
                                        borderRadius:
                                            const BorderRadius.vertical(
                                              top: Radius.circular(
                                                AppRadius.sm,
                                              ),
                                            ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                point.label,
                                style: theme.textTheme.labelSmall,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _BreakdownBarRow extends StatelessWidget {
  const _BreakdownBarRow({
    required this.bar,
    required this.currencyCode,
    required this.isIncome,
  });

  final LedgerBreakdownBar bar;
  final String currencyCode;
  final bool isIncome;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fill = (bar.sharePercent / 100).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                bar.label,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AmountDisplay(
              minorUnits: bar.amountMinor,
              currencyCode: currencyCode,
              size: AmountSize.small,
              tone: isIncome ? AmountTone.income : AmountTone.expense,
            ),
            const SizedBox(width: AppSpacing.xs),
            Text('(${bar.sharePercent}%)', style: theme.textTheme.bodySmall),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        ClipRRect(
          borderRadius: AppRadius.fullAll,
          child: Container(
            height: 8,
            width: double.infinity,
            color: theme.colorScheme.surfaceContainerHighest,
            child: Align(
              alignment: Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: fill,
                child: Container(height: 8, color: Color(bar.colorValue)),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
