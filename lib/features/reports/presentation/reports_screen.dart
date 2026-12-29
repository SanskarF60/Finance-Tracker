import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/state/finance_providers.dart';
import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/widgets.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:my_expense_book/domain/value_objects/domain_enums.dart';
import 'package:my_expense_book/features/ledgers/presentation/ledger_icons.dart';

String _formatMoney(int minorUnits, String currencyCode) {
  final symbol = switch (currencyCode.toUpperCase()) {
    'INR' => '₹',
    'USD' => r'$',
    'EUR' => '€',
    'GBP' => '£',
    'JPY' => '¥',
    _ => '$currencyCode ',
  };
  final value = minorUnits / 100.0;
  final formatted = minorUnits % 100 == 0
      ? NumberFormat.decimalPattern().format(value.round())
      : NumberFormat('#,##0.00').format(value);
  return '$symbol$formatted';
}

enum _SpendingPeriod { week, month, year }

/// Tappy-inspired Spending / Analytics screen with Week, Month, Year tabs,
/// pace projection, 12-month bar chart, and emoji category breakdown.
class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _SpendingPeriod _period = _SpendingPeriod.month;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final financeAsync = ref.watch(financeStateProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Spending',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Settings',
            onPressed: () => context.push('/settings'),
            icon: const Icon(Icons.tune_rounded),
          ),
        ],
      ),
      body: financeAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => AppErrorState(
          title: 'Could Not Load Analytics',
          message: error.toString(),
          onRetry: () => ref.read(financeStateProvider.notifier).retry(),
        ),
        data: (state) {
          final now = DateTime.now().toLocal();
          final today = DateTime(now.year, now.month, now.day);
          final currencyCode =
              state.activeBook?.currencyCode ??
              state.settings.defaultCurrencyCode;

          late final DateTime startLocal;
          late final DateTime endLocal;
          late final String periodNoun;
          switch (_period) {
            case _SpendingPeriod.week:
              final weekdayOffset = today.weekday - 1;
              startLocal = today.subtract(Duration(days: weekdayOffset));
              endLocal = startLocal.add(const Duration(days: 6));
              periodNoun = 'week';
            case _SpendingPeriod.month:
              startLocal = DateTime(today.year, today.month, 1);
              endLocal = DateTime(today.year, today.month + 1, 0);
              periodNoun = 'month';
            case _SpendingPeriod.year:
              startLocal = DateTime(today.year, 1, 1);
              endLocal = DateTime(today.year, 12, 31);
              periodNoun = 'year';
          }

          var spentMinor = 0;
          var incomeMinor = 0;
          final byLedgerMinor = <String, int>{};
          final monthlyTotals = List<int>.filled(12, 0);

          for (final tx in state.transactions) {
            final d = tx.transactionDate.toLocal();
            final txDay = DateTime(d.year, d.month, d.day);

            if (tx.type == TransactionType.expense && d.year == today.year) {
              monthlyTotals[d.month - 1] += tx.amountMinor;
            }

            if (txDay.isBefore(startLocal) || txDay.isAfter(endLocal)) {
              continue;
            }
            if (tx.type == TransactionType.expense) {
              spentMinor += tx.amountMinor;
              final lid = tx.ledgerId;
              if (lid != null) {
                byLedgerMinor[lid] = (byLedgerMinor[lid] ?? 0) + tx.amountMinor;
              }
            } else if (tx.type == TransactionType.income) {
              incomeMinor += tx.amountMinor;
            }
          }

          final ledgerMap = <String, Ledger>{
            for (final l in state.ledgers) l.id: l,
          };
          for (final ledger in state.ledgers) {
            if (ledger.parentId == null &&
                !ledger.isArchived &&
                ledger.type == LedgerType.expense) {
              byLedgerMinor.putIfAbsent(ledger.id, () => 0);
            }
          }

          final sortedCategories = byLedgerMinor.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));

          final daysElapsed = (today.difference(startLocal).inDays + 1).clamp(
            1,
            366,
          );
          final totalDaysInPeriod = (endLocal.difference(startLocal).inDays + 1)
              .clamp(1, 366);
          final dailyAvgMinor = (spentMinor / daysElapsed).round();
          final projectedMinor = dailyAvgMinor * totalDaysInPeriod;

          return ListView(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.sm,
              AppSpacing.lg,
              AppSpacing.xl,
            ),
            children: [
              // Week / Month / Year pill selector
              Row(
                children: [
                  _PeriodPill(
                    label: 'Week',
                    selected: _period == _SpendingPeriod.week,
                    onTap: () => setState(() => _period = _SpendingPeriod.week),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _PeriodPill(
                    label: 'Month',
                    selected: _period == _SpendingPeriod.month,
                    onTap: () =>
                        setState(() => _period = _SpendingPeriod.month),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  _PeriodPill(
                    label: 'Year',
                    selected: _period == _SpendingPeriod.year,
                    onTap: () => setState(() => _period = _SpendingPeriod.year),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),

              // Spent & Income cards
              Row(
                children: [
                  Expanded(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(AppSpacing.lg),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Spent this $periodNoun',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.xs),
                            Text(
                              _formatMoney(spentMinor, currencyCode),
                              style: theme.textTheme.headlineSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_period != _SpendingPeriod.year) ...[
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(AppSpacing.lg),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Income this $periodNoun',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                incomeMinor > 0
                                    ? _formatMoney(incomeMinor, currencyCode)
                                    : '—',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: incomeMinor > 0
                                      ? context.semanticColors.income
                                      : colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),

              if (_period != _SpendingPeriod.year) ...[
                const SizedBox(height: AppSpacing.md),
                RichText(
                  text: TextSpan(
                    style: theme.textTheme.bodyMedium,
                    children: [
                      TextSpan(
                        text: 'On pace for ',
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                      TextSpan(
                        text: _formatMoney(projectedMinor, currencyCode),
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${_formatMoney(dailyAvgMinor, currencyCode)}/day average',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],

              if (_period == _SpendingPeriod.year) ...[
                const SizedBox(height: AppSpacing.md),
                _YearlyBarChartCard(
                  monthlyTotals: monthlyTotals,
                  accentColor: colorScheme.primary,
                ),
              ],

              const SizedBox(height: AppSpacing.lg),
              Text(
                'By category',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (sortedCategories.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppSpacing.lg,
                  ),
                  child: Center(
                    child: Text(
                      'No expenses recorded for this $periodNoun yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                for (final entry in sortedCategories) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF141418),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                    child: _CategoryBreakdownRow(
                      ledger: ledgerMap[entry.key],
                      amountMinor: entry.value,
                      totalSpentMinor: spentMinor,
                      currencyCode: currencyCode,
                      onTap: () => context.push('/ledgers/${entry.key}'),
                    ),
                  ),
                  if (entry != sortedCategories.last)
                    const SizedBox(height: 8),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _PeriodPill extends StatelessWidget {
  const _PeriodPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? colorScheme.onSurface
                : colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? colorScheme.onSurface
                  : colorScheme.outlineVariant,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: theme.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
                color: selected ? colorScheme.surface : colorScheme.onSurface,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _YearlyBarChartCard extends StatelessWidget {
  const _YearlyBarChartCard({
    required this.monthlyTotals,
    required this.accentColor,
  });

  final List<int> monthlyTotals;
  final Color accentColor;

  static const _months = [
    'J',
    'F',
    'M',
    'A',
    'M',
    'J',
    'J',
    'A',
    'S',
    'O',
    'N',
    'D',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final maxVal = monthlyTotals.reduce((a, b) => a > b ? a : b);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Monthly totals',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < 12; i++) ...[
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: maxVal > 0
                                  ? (monthlyTotals[i] / maxVal).clamp(0.05, 1.0)
                                  : 0.05,
                              child: Container(
                                width: 14,
                                decoration: BoxDecoration(
                                  color: monthlyTotals[i] > 0
                                      ? accentColor
                                      : colorScheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _months[i],
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CategoryBreakdownRow extends StatelessWidget {
  const _CategoryBreakdownRow({
    required this.ledger,
    required this.amountMinor,
    required this.totalSpentMinor,
    required this.currencyCode,
    required this.onTap,
  });

  final Ledger? ledger;
  final int amountMinor;
  final int totalSpentMinor;
  final String currencyCode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final name = ledger?.name ?? 'Other';
    final emoji = LedgerIconCatalog.emojiFor(ledger?.icon ?? 'category');
    final accent = ledger != null ? Color(ledger!.color) : colorScheme.primary;
    final pct = totalSpentMinor > 0
        ? ((amountMinor / totalSpentMinor) * 100).round()
        : 0;
    final ratio = totalSpentMinor > 0
        ? (amountMinor / totalSpentMinor).clamp(0.0, 1.0)
        : 0.0;

    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.smAll,
      child: IntrinsicHeight(
        child: Row(
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(emoji, style: const TextStyle(fontSize: 20)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Text(
                          name,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Text(
                        _formatMoney(amountMinor, currencyCode),
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                  if (totalSpentMinor > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 5,
                              backgroundColor:
                                  colorScheme.surfaceContainerHighest,
                              valueColor: AlwaysStoppedAnimation<Color>(accent),
                            ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Text(
                          '$pct%',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
