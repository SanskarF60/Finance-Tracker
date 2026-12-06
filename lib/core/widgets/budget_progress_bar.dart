import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/amount_display.dart';
import 'package:my_expense_book/core/widgets/app_status_badge.dart';

/// Budget progress bar supporting normal, warning, and overspent states.
///
/// Overspent budgets display a red indicator and the actual percentage
/// (e.g. `135%`) while clamping the visual bar fill to 100% so it never
/// overflows the track.
class BudgetProgressBar extends StatelessWidget {
  const BudgetProgressBar({
    required this.label,
    required this.spentMinor,
    required this.limitMinor,
    this.currencyCode = 'USD',
    this.warningThresholdPercent = 80,
    super.key,
  });

  final String label;
  final int spentMinor;
  final int limitMinor;
  final String currencyCode;
  final int warningThresholdPercent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = context.semanticColors;

    final int actualPercent;
    final double clampedFill;
    if (limitMinor <= 0) {
      actualPercent = spentMinor > 0 ? 100 : 0;
      clampedFill = spentMinor > 0 ? 1.0 : 0.0;
    } else {
      actualPercent = ((spentMinor * 100) / limitMinor).round();
      clampedFill = (spentMinor / limitMinor).clamp(0.0, 1.0);
    }

    final bool isOverspent = spentMinor > limitMinor && limitMinor > 0;
    final bool isWarning =
        !isOverspent && actualPercent >= warningThresholdPercent;

    final Color barColor = isOverspent
        ? semantic.expense
        : isWarning
        ? semantic.warning
        : colorScheme.primary;

    final StatusTone badgeTone = isOverspent
        ? StatusTone.expense
        : isWarning
        ? StatusTone.warning
        : StatusTone.neutral;

    return Semantics(
      label: '$label, $actualPercent% used',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AppStatusBadge(
                label: '$actualPercent%',
                tone: badgeTone,
                icon: isOverspent ? Icons.warning_amber_rounded : null,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          ClipRRect(
            borderRadius: AppRadius.fullAll,
            child: Container(
              height: 8,
              width: double.infinity,
              color: colorScheme.surfaceContainerHighest,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionallySizedBox(
                  widthFactor: clampedFill,
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: barColor,
                      borderRadius: AppRadius.fullAll,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xs),
          Wrap(
            spacing: AppSpacing.xs,
            runSpacing: AppSpacing.xxs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AmountDisplay(
                minorUnits: spentMinor,
                currencyCode: currencyCode,
                tone: isOverspent ? AmountTone.expense : AmountTone.neutral,
                size: AmountSize.small,
              ),
              Text(
                'of',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              AmountDisplay(
                minorUnits: limitMinor,
                currencyCode: currencyCode,
                tone: AmountTone.neutral,
                size: AmountSize.small,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
