import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/amount_display.dart';

/// List tile for a ledger or nested sub-ledger with optional hierarchy depth.
class LedgerListTile extends StatelessWidget {
  const LedgerListTile({
    required this.name,
    required this.minorUnits,
    this.currencyCode = 'USD',
    this.tone = AmountTone.neutral,
    this.subtitle,
    this.icon = Icons.folder_outlined,
    this.accentColor,
    this.depth = 0,
    this.hasChildren = false,
    this.isExpanded = false,
    this.onTap,
    super.key,
  });

  final String name;
  final int minorUnits;
  final String currencyCode;
  final AmountTone tone;
  final String? subtitle;
  final IconData icon;
  final Color? accentColor;
  final int depth;
  final bool hasChildren;
  final bool isExpanded;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final clampedDepth = depth.clamp(0, 4);
    final indent = clampedDepth * AppSpacing.lg;
    final badgeColor = accentColor ?? colorScheme.primary;

    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.lg + indent,
            AppSpacing.md,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: badgeColor.withValues(alpha: 0.12),
                  borderRadius: AppRadius.smAll,
                ),
                child: Icon(icon, size: AppIconSizes.sm, color: badgeColor),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      name,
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
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              AmountDisplay(
                minorUnits: minorUnits,
                currencyCode: currencyCode,
                tone: tone,
                size: AmountSize.medium,
              ),
              if (hasChildren) ...[
                const SizedBox(width: AppSpacing.xs),
                Icon(
                  isExpanded ? Icons.keyboard_arrow_down : Icons.chevron_right,
                  size: AppIconSizes.md,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
