import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/amount_display.dart';

/// Visual kind of a transaction row (purely presentational).
enum TransactionKind { income, expense, transfer }

/// List tile displaying a single transaction summary.
class TransactionListTile extends StatelessWidget {
  const TransactionListTile({
    required this.title,
    required this.minorUnits,
    required this.kind,
    this.currencyCode = 'USD',
    this.subtitle,
    this.emoji,
    this.icon,
    this.trailingBadge,
    this.onTap,
    super.key,
  });

  final String title;
  final int minorUnits;
  final TransactionKind kind;
  final String currencyCode;
  final String? subtitle;
  final String? emoji;
  final IconData? icon;
  final Widget? trailingBadge;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final semantic = context.semanticColors;

    final (
      Color iconBg,
      Color iconFg,
      IconData defaultIcon,
      AmountTone tone,
    ) = switch (kind) {
      TransactionKind.income => (
        semantic.incomeContainer,
        semantic.income,
        Icons.arrow_downward_rounded,
        AmountTone.income,
      ),
      TransactionKind.expense => (
        semantic.expenseContainer,
        semantic.expense,
        Icons.arrow_upward_rounded,
        AmountTone.expense,
      ),
      TransactionKind.transfer => (
        semantic.transferContainer,
        semantic.transfer,
        Icons.swap_horiz_rounded,
        AmountTone.transfer,
      ),
    };

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: Row(
            children: [
              if (emoji != null)
                SizedBox(
                  width: 40,
                  height: 40,
                  child: Center(
                    child: Text(emoji!, style: const TextStyle(fontSize: 26)),
                  ),
                )
              else
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: AppRadius.mdAll,
                  ),
                  child: Icon(
                    icon ?? defaultIcon,
                    size: AppIconSizes.md,
                    color: iconFg,
                  ),
                ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        subtitle!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  AmountDisplay(
                    minorUnits: minorUnits,
                    currencyCode: currencyCode,
                    tone: tone,
                    size: AmountSize.medium,
                    showSign: kind != TransactionKind.transfer,
                  ),
                  if (trailingBadge != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    trailingBadge!,
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
