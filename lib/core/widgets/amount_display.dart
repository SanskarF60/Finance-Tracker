import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';

/// Semantic tone for displaying monetary amounts.
enum AmountTone { neutral, income, expense, transfer }

/// Visual size preset for [AmountDisplay].
enum AmountSize { small, medium, large, hero }

/// Pure presentation widget that formats integer minor currency units
/// with tabular figures and semantic coloring.
class AmountDisplay extends StatelessWidget {
  const AmountDisplay({
    required this.minorUnits,
    this.currencyCode = 'USD',
    this.currencySymbol,
    this.decimalDigits = 2,
    this.tone = AmountTone.neutral,
    this.size = AmountSize.medium,
    this.showSign = false,
    this.textAlign,
    super.key,
  });

  /// Monetary value in integer minor units (e.g. 1250 = $12.50).
  final int minorUnits;
  final String currencyCode;
  final String? currencySymbol;
  final int decimalDigits;
  final AmountTone tone;
  final AmountSize size;
  final bool showSign;
  final TextAlign? textAlign;

  String _formatAmount() {
    final absUnits = minorUnits.abs();
    final divisor = _pow10(decimalDigits);
    final whole = absUnits ~/ divisor;
    final fraction = absUnits % divisor;

    final intFormatter = NumberFormat.decimalPattern();
    final wholeStr = intFormatter.format(whole);
    final fractionStr = decimalDigits > 0
        ? '.${fraction.toString().padLeft(decimalDigits, '0')}'
        : '';

    final symbol = currencySymbol ?? _defaultSymbol(currencyCode);
    final signPrefix = _resolveSignPrefix();

    return '$signPrefix$symbol$wholeStr$fractionStr';
  }

  String _resolveSignPrefix() {
    if (minorUnits < 0) return '-';
    if (!showSign || minorUnits == 0) return '';
    return switch (tone) {
      AmountTone.income => '+',
      AmountTone.expense => '-',
      AmountTone.neutral || AmountTone.transfer => '',
    };
  }

  static int _pow10(int exponent) {
    var result = 1;
    for (var i = 0; i < exponent; i++) {
      result *= 10;
    }
    return result;
  }

  static String _defaultSymbol(String code) {
    return switch (code.toUpperCase()) {
      'USD' => r'$',
      'EUR' => '€',
      'GBP' => '£',
      'INR' => '₹',
      'JPY' => '¥',
      _ => '$code ',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.semanticColors;

    final color = switch (tone) {
      AmountTone.income => semantic.income,
      AmountTone.expense => semantic.expense,
      AmountTone.transfer => semantic.transfer,
      AmountTone.neutral => theme.colorScheme.onSurface,
    };

    final baseStyle = switch (size) {
      AmountSize.small => theme.textTheme.bodySmall,
      AmountSize.medium => theme.textTheme.bodyLarge,
      AmountSize.large => theme.textTheme.titleLarge,
      AmountSize.hero => theme.textTheme.headlineMedium,
    };

    final formatted = _formatAmount();

    return Semantics(
      label: formatted,
      child: Text(
        formatted,
        textAlign: textAlign,
        style: (baseStyle ?? const TextStyle()).copyWith(
          color: color,
          fontWeight: FontWeight.w600,
          fontFeatures: AppTypography.tabularFigures,
        ),
      ),
    );
  }
}
