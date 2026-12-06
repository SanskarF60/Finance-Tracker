import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/domain/entities/ledger.dart';

/// Displays an ancestor-to-current breadcrumb trail for nested ledgers.
class LedgerBreadcrumbs extends StatelessWidget {
  const LedgerBreadcrumbs({required this.chain, this.onTapLedger, super.key});

  /// Ordered list from root ancestor down to the current ledger.
  final List<Ledger> chain;
  final ValueChanged<Ledger>? onTapLedger;

  @override
  Widget build(BuildContext context) {
    if (chain.isEmpty) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < chain.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: AppIconSizes.xs,
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            InkWell(
              onTap: onTapLedger != null ? () => onTapLedger!(chain[i]) : null,
              borderRadius: AppRadius.smAll,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.xs,
                  vertical: AppSpacing.xxs,
                ),
                child: Text(
                  chain[i].name,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: i == chain.length - 1
                        ? FontWeight.w600
                        : FontWeight.w400,
                    color: i == chain.length - 1
                        ? colorScheme.onSurface
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
