import 'package:flutter/material.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';
import 'package:my_expense_book/core/utils/money_input_parser.dart';

/// Pure string-buffer helper for numeric keypad input (max 2 decimal places).
abstract final class AmountInputBuffer {
  static String appendDigit(String current, String digit) {
    if (!RegExp(r'^\d$').hasMatch(digit)) return current;
    if (current == '0') return digit;

    final dotIndex = current.indexOf('.');
    if (dotIndex != -1) {
      final decimals = current.length - dotIndex - 1;
      if (decimals >= 2) return current;
    } else if (current.length >= 9) {
      return current;
    }

    return '$current$digit';
  }

  static String appendDecimal(String current) {
    if (current.contains('.')) return current;
    if (current.isEmpty) return '0.';
    return '$current.';
  }

  static String backspace(String current) {
    if (current.length <= 1) return '0';
    return current.substring(0, current.length - 1);
  }

  static int? toMinorUnits(String current) {
    return MoneyInputParser.tryParseMinor(current);
  }
}

/// Compact 4x3 numeric keypad for fast transaction amount entry.
class NumericKeypad extends StatelessWidget {
  const NumericKeypad({
    required this.onDigit,
    required this.onDecimal,
    required this.onBackspace,
    required this.onClear,
    this.enabled = true,
    this.buttonHeight = 48,
    super.key,
  });

  final ValueChanged<String> onDigit;
  final VoidCallback onDecimal;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final bool enabled;
  final double buttonHeight;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['.', '0', 'backspace'],
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 6),
          Row(
            children: [
              for (var c = 0; c < rows[r].length; c++) ...[
                if (c > 0) const SizedBox(width: 6),
                Expanded(
                  child: _KeypadButton(
                    token: rows[r][c],
                    enabled: enabled,
                    height: buttonHeight,
                    onTap: () {
                      final token = rows[r][c];
                      if (token == '.') {
                        onDecimal();
                      } else if (token == 'backspace') {
                        onBackspace();
                      } else {
                        onDigit(token);
                      }
                    },
                    onLongPress: rows[r][c] == 'backspace' && enabled
                        ? onClear
                        : null,
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.token,
    required this.enabled,
    required this.height,
    required this.onTap,
    this.onLongPress,
  });

  final String token;
  final bool enabled;
  final double height;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isBackspace = token == 'backspace';

    return Semantics(
      button: true,
      label: isBackspace
          ? 'Backspace'
          : token == '.'
          ? 'Decimal point'
          : 'Digit $token',
      child: Container(
        decoration: BoxDecoration(
          borderRadius: AppRadius.mdAll,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              colorScheme.surfaceContainerHigh,
              colorScheme.surfaceContainerLow,
            ],
          ),
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(alpha: 0.6),
            width: 0.8,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.16),
              blurRadius: 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: AppRadius.mdAll,
          child: InkWell(
            onTap: enabled ? onTap : null,
            onLongPress: onLongPress,
            borderRadius: AppRadius.mdAll,
            child: SizedBox(
              height: height,
              child: Center(
                child: isBackspace
                    ? Icon(
                        Icons.backspace_outlined,
                        size: AppIconSizes.md,
                        color: colorScheme.onSurface,
                      )
                    : Text(
                        token,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
