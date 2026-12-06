import 'package:my_expense_book/domain/value_objects/domain_enums.dart';

/// Pure integer minor-unit parser and account classification helpers.
abstract final class MoneyInputParser {
  /// Parses a decimal string (e.g. `"125.50"`, `"-40.25"`, `"500"`) into
  /// integer minor units without using floating-point arithmetic.
  ///
  /// Returns `null` if the input is not a valid decimal number.
  static int? tryParseMinor(String raw, {int decimalDigits = 2}) {
    final trimmed = raw.trim().replaceAll(',', '');
    if (trimmed.isEmpty) return null;

    final isNegative = trimmed.startsWith('-');
    final unsigned = (isNegative || trimmed.startsWith('+'))
        ? trimmed.substring(1)
        : trimmed;
    if (unsigned.isEmpty) return null;

    final parts = unsigned.split('.');
    if (parts.length > 2) return null;

    final wholePart = parts[0].isEmpty ? '0' : parts[0];
    final fracPart = parts.length == 2 ? parts[1] : '';

    if (!RegExp(r'^\d+$').hasMatch(wholePart)) return null;
    if (fracPart.isNotEmpty && !RegExp(r'^\d+$').hasMatch(fracPart)) {
      return null;
    }
    if (fracPart.length > decimalDigits) return null;

    final whole = int.tryParse(wholePart);
    if (whole == null) return null;

    final paddedFrac = fracPart.padRight(decimalDigits, '0');
    final frac = paddedFrac.isEmpty ? 0 : int.tryParse(paddedFrac);
    if (frac == null) return null;

    var scale = 1;
    for (var i = 0; i < decimalDigits; i++) {
      scale *= 10;
    }

    final total = whole * scale + frac;
    return isNegative ? -total : total;
  }

  /// Formats integer minor units as an editable decimal string (e.g. `1250` -> `"12.50"`).
  static String formatEditable(int minorUnits, {int decimalDigits = 2}) {
    final sign = minorUnits < 0 ? '-' : '';
    final abs = minorUnits.abs();
    var scale = 1;
    for (var i = 0; i < decimalDigits; i++) {
      scale *= 10;
    }
    final whole = abs ~/ scale;
    final frac = abs % scale;
    if (decimalDigits == 0) return '$sign$whole';
    return '$sign$whole.${frac.toString().padLeft(decimalDigits, '0')}';
  }
}

/// Asset vs Liability classification helpers for [AccountType].
extension AccountTypeClassification on AccountType {
  bool get isLiability => this == AccountType.card || this == AccountType.loan;

  bool get isAsset => !isLiability;

  String get displayLabel => switch (this) {
    AccountType.cash => 'Cash',
    AccountType.bank => 'Bank',
    AccountType.wallet => 'Wallet',
    AccountType.card => 'Credit Card',
    AccountType.loan => 'Loan',
    AccountType.other => 'Other',
  };
}
