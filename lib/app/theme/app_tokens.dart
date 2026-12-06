import 'package:flutter/material.dart';

/// Centralized color tokens for My Expense Book.
abstract final class AppColors {
  /// Primary brand seed color (#6D28D9).
  static const Color primary = Color(0xFF6D28D9);

  // Light theme semantic financial colors
  static const Color incomeLight = Color(0xFF15803D);
  static const Color onIncomeLight = Color(0xFFFFFFFF);
  static const Color incomeContainerLight = Color(0xFFDCFCE7);

  static const Color expenseLight = Color(0xFFDC2626);
  static const Color onExpenseLight = Color(0xFFFFFFFF);
  static const Color expenseContainerLight = Color(0xFFFEE2E2);

  static const Color warningLight = Color(0xFFD97706);
  static const Color onWarningLight = Color(0xFFFFFFFF);
  static const Color warningContainerLight = Color(0xFFFEF3C7);

  static const Color transferLight = Color(0xFF475569);
  static const Color transferContainerLight = Color(0xFFF1F5F9);

  // Dark theme semantic financial colors
  static const Color incomeDark = Color(0xFF4ADE80);
  static const Color onIncomeDark = Color(0xFF052E16);
  static const Color incomeContainerDark = Color(0xFF14532D);

  static const Color expenseDark = Color(0xFFF87171);
  static const Color onExpenseDark = Color(0xFF450A0A);
  static const Color expenseContainerDark = Color(0xFF7F1D1D);

  static const Color warningDark = Color(0xFFFBBF24);
  static const Color onWarningDark = Color(0xFF451A03);
  static const Color warningContainerDark = Color(0xFF78350F);

  static const Color transferDark = Color(0xFF94A3B8);
  static const Color transferContainerDark = Color(0xFF1E293B);
}

/// Theme extension providing semantic financial colors across light/dark themes.
@immutable
class AppSemanticColors extends ThemeExtension<AppSemanticColors> {
  const AppSemanticColors({
    required this.income,
    required this.onIncome,
    required this.incomeContainer,
    required this.expense,
    required this.onExpense,
    required this.expenseContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.transfer,
    required this.transferContainer,
  });

  final Color income;
  final Color onIncome;
  final Color incomeContainer;
  final Color expense;
  final Color onExpense;
  final Color expenseContainer;
  final Color warning;
  final Color onWarning;
  final Color warningContainer;
  final Color transfer;
  final Color transferContainer;

  static const AppSemanticColors light = AppSemanticColors(
    income: AppColors.incomeLight,
    onIncome: AppColors.onIncomeLight,
    incomeContainer: AppColors.incomeContainerLight,
    expense: AppColors.expenseLight,
    onExpense: AppColors.onExpenseLight,
    expenseContainer: AppColors.expenseContainerLight,
    warning: AppColors.warningLight,
    onWarning: AppColors.onWarningLight,
    warningContainer: AppColors.warningContainerLight,
    transfer: AppColors.transferLight,
    transferContainer: AppColors.transferContainerLight,
  );

  static const AppSemanticColors dark = AppSemanticColors(
    income: AppColors.incomeDark,
    onIncome: AppColors.onIncomeDark,
    incomeContainer: AppColors.incomeContainerDark,
    expense: AppColors.expenseDark,
    onExpense: AppColors.onExpenseDark,
    expenseContainer: AppColors.expenseContainerDark,
    warning: AppColors.warningDark,
    onWarning: AppColors.onWarningDark,
    warningContainer: AppColors.warningContainerDark,
    transfer: AppColors.transferDark,
    transferContainer: AppColors.transferContainerDark,
  );

  @override
  AppSemanticColors copyWith({
    Color? income,
    Color? onIncome,
    Color? incomeContainer,
    Color? expense,
    Color? onExpense,
    Color? expenseContainer,
    Color? warning,
    Color? onWarning,
    Color? warningContainer,
    Color? transfer,
    Color? transferContainer,
  }) {
    return AppSemanticColors(
      income: income ?? this.income,
      onIncome: onIncome ?? this.onIncome,
      incomeContainer: incomeContainer ?? this.incomeContainer,
      expense: expense ?? this.expense,
      onExpense: onExpense ?? this.onExpense,
      expenseContainer: expenseContainer ?? this.expenseContainer,
      warning: warning ?? this.warning,
      onWarning: onWarning ?? this.onWarning,
      warningContainer: warningContainer ?? this.warningContainer,
      transfer: transfer ?? this.transfer,
      transferContainer: transferContainer ?? this.transferContainer,
    );
  }

  @override
  AppSemanticColors lerp(ThemeExtension<AppSemanticColors>? other, double t) {
    if (other is! AppSemanticColors) return this;
    return AppSemanticColors(
      income: Color.lerp(income, other.income, t)!,
      onIncome: Color.lerp(onIncome, other.onIncome, t)!,
      incomeContainer: Color.lerp(incomeContainer, other.incomeContainer, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
      onExpense: Color.lerp(onExpense, other.onExpense, t)!,
      expenseContainer: Color.lerp(
        expenseContainer,
        other.expenseContainer,
        t,
      )!,
      warning: Color.lerp(warning, other.warning, t)!,
      onWarning: Color.lerp(onWarning, other.onWarning, t)!,
      warningContainer: Color.lerp(
        warningContainer,
        other.warningContainer,
        t,
      )!,
      transfer: Color.lerp(transfer, other.transfer, t)!,
      transferContainer: Color.lerp(
        transferContainer,
        other.transferContainer,
        t,
      )!,
    );
  }
}

/// Convenience accessor for [AppSemanticColors] from [BuildContext].
extension AppSemanticColorsX on BuildContext {
  AppSemanticColors get semanticColors =>
      Theme.of(this).extension<AppSemanticColors>() ?? AppSemanticColors.light;
}

/// Spacing scale tokens (4px base grid).
abstract final class AppSpacing {
  static const double xxs = 2;
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;
}

/// Border width tokens.
abstract final class AppBorders {
  static const double thin = 1;
  static const double medium = 1.5;
  static const double thick = 2;
}

/// Corner radius tokens.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double full = 999;

  static const BorderRadius smAll = BorderRadius.all(Radius.circular(sm));
  static const BorderRadius mdAll = BorderRadius.all(Radius.circular(md));
  static const BorderRadius lgAll = BorderRadius.all(Radius.circular(lg));
  static const BorderRadius xlAll = BorderRadius.all(Radius.circular(xl));
  static const BorderRadius fullAll = BorderRadius.all(Radius.circular(full));
}

/// Icon size tokens.
abstract final class AppIconSizes {
  static const double xs = 14;
  static const double sm = 18;
  static const double md = 22;
  static const double lg = 24;
  static const double xl = 32;
  static const double xxl = 48;
}

/// Restrained animation duration and curve tokens.
abstract final class AppDurations {
  static const Duration fast = Duration(milliseconds: 120);
  static const Duration normal = Duration(milliseconds: 200);
  static const Duration slow = Duration(milliseconds: 300);
  static const Curve standardCurve = Curves.easeOutCubic;
}

/// Typography helpers, including tabular figures for financial amounts.
abstract final class AppTypography {
  static const List<FontFeature> tabularFigures = [
    FontFeature.tabularFigures(),
  ];

  static TextTheme textTheme(TextTheme base) {
    return base.copyWith(
      headlineSmall: base.headlineSmall?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
      titleLarge: base.titleLarge?.copyWith(
        fontWeight: FontWeight.w600,
        letterSpacing: -0.1,
      ),
      titleMedium: base.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      titleSmall: base.titleSmall?.copyWith(fontWeight: FontWeight.w600),
      labelLarge: base.labelLarge?.copyWith(fontWeight: FontWeight.w600),
    );
  }
}
