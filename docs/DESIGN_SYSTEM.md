# Design System — My Expense Book

## Visual Direction

- Minimal, professional, modern mobile UI inspired by fast, low-friction expense entry.
- Restrained visual elements, clear typography, no excessive gradients or animations.
- Full support for **Light**, **Dark**, and **System** themes (`ThemeMode.system` default).

## Color Tokens

- **Primary Seed Color:** `#6D28D9` (`AppColors.primary`)
- **Semantic Financial Colors (`AppSemanticColors` `ThemeExtension`):**
  - **Income:** Green (`#15803D` light / `#4ADE80` dark)
  - **Expense:** Red (`#DC2626` light / `#F87171` dark)
  - **Budget Warning:** Amber (`#D97706` light / `#FBBF24` dark)
  - **Transfer:** Slate (`#475569` light / `#94A3B8` dark)

## Token Modules (`lib/app/theme/`)

- `AppColors` & `AppSemanticColors` (light & dark semantic palettes)
- `AppSpacing` (`xxs` 2dp to `xxxl` 48dp on a 4dp grid)
- `AppRadius` (`sm` 8, `md` 12, `lg` 16, `xl` 24, `full` 999)
- `AppBorders` (`thin` 1, `medium` 1.5, `thick` 2)
- `AppIconSizes` (`xs` 14 to `xxl` 48)
- `AppDurations` (`fast` 120ms, `normal` 200ms, `slow` 300ms)
- `AppTypography` (tabular figures `FontFeature.tabularFigures()` for financial amounts)
- `AppTheme.light` / `AppTheme.dark` + `themeModeProvider` (`ThemeMode.system` default)

## Reusable Components (`lib/core/widgets/`)

- `AppPrimaryButton`, `AppSecondaryButton`
- `AmountDisplay`
- `FinancialSummaryCard`
- `LedgerListTile`
- `BudgetProgressBar` (clamps fill to 100% while displaying actual % and red indicator when overspent)
- `TransactionListTile`
- `AppEmptyState`, `AppErrorState`
- `AppConfirmationDialog`, `AppBottomSheet`
- `AppTextField`, `AppSelectorField`, `AppSegmentedSelector`
- `AppStatusBadge`
- `AppSkeletonBox`, `AppSkeletonListTile`
- Development-only `ComponentShowcaseScreen` (accessible via `kDebugMode` on `LaunchScreen`)

## Accessibility & Platform Conventions

- Material 3 (`useMaterial3: true`) with adaptive platform conventions for iOS and Android.
- Semantic labels for icons, actions, and financial figures for screen readers.
- Full keyboard navigation and minimum touch-target sizing.
