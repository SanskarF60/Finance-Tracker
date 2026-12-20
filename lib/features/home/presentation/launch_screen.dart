import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/widgets/app_buttons.dart';
import 'package:my_expense_book/features/settings/presentation/component_showcase_screen.dart';

/// Temporary launch screen used during initial project scaffolding.
class LaunchScreen extends StatelessWidget {
  const LaunchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Semantics(
                  label: 'My Expense Book logo',
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: colorScheme.primaryContainer,
                      borderRadius: AppRadius.lgAll,
                    ),
                    child: Icon(
                      Icons.account_balance_wallet_outlined,
                      size: AppIconSizes.xl,
                      color: colorScheme.onPrimaryContainer,
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.lg),
                Text(
                  'My Expen\$e Book',
                  style: theme.textTheme.headlineSmall,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  'Offline-first personal and business finance tracker',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (kDebugMode) ...[
                  const SizedBox(height: AppSpacing.xl),
                  AppSecondaryButton(
                    label: 'Component Showcase (Dev)',
                    icon: Icons.palette_outlined,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ComponentShowcaseScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
