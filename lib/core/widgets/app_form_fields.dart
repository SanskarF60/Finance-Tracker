import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:my_expense_book/app/theme/app_tokens.dart';

/// Standard labeled text input using the app's [InputDecorationTheme].
class AppTextField extends StatelessWidget {
  const AppTextField({
    this.controller,
    this.label,
    this.hint,
    this.helperText,
    this.errorText,
    this.prefixIcon,
    this.suffixIcon,
    this.keyboardType,
    this.textInputAction,
    this.inputFormatters,
    this.maxLines = 1,
    this.enabled = true,
    this.onChanged,
    super.key,
  });

  final TextEditingController? controller;
  final String? label;
  final String? hint;
  final String? helperText;
  final String? errorText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final List<TextInputFormatter>? inputFormatters;
  final int maxLines;
  final bool enabled;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      enabled: enabled,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      inputFormatters: inputFormatters,
      maxLines: maxLines,
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helperText,
        errorText: errorText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
      ),
    );
  }
}

/// Tappable selector field for choosing entities such as accounts, ledgers, or dates.
class AppSelectorField extends StatelessWidget {
  const AppSelectorField({
    required this.label,
    required this.onTap,
    this.valueText,
    this.placeholder = 'Select',
    this.leadingIcon,
    this.errorText,
    this.enabled = true,
    super.key,
  });

  final String label;
  final String? valueText;
  final String placeholder;
  final IconData? leadingIcon;
  final String? errorText;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final hasValue = valueText != null && valueText!.isNotEmpty;

    return Semantics(
      button: true,
      enabled: enabled,
      label: '$label: ${hasValue ? valueText : placeholder}',
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: AppRadius.mdAll,
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            errorText: errorText,
            enabled: enabled,
            prefixIcon: leadingIcon != null ? Icon(leadingIcon) : null,
            suffixIcon: const Icon(Icons.keyboard_arrow_down_rounded),
          ),
          child: Text(
            hasValue ? valueText! : placeholder,
            style: theme.textTheme.bodyLarge?.copyWith(
              color: hasValue
                  ? colorScheme.onSurface
                  : colorScheme.onSurfaceVariant,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

/// Option descriptor for [AppSegmentedSelector].
class AppSegmentOption<T> {
  const AppSegmentOption({required this.value, required this.label, this.icon});

  final T value;
  final String label;
  final IconData? icon;
}

/// Clean segmented selector for switching between mutually exclusive options.
class AppSegmentedSelector<T> extends StatelessWidget {
  const AppSegmentedSelector({
    required this.options,
    required this.selected,
    required this.onChanged,
    super.key,
  });

  final List<AppSegmentOption<T>> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<T>(
      showSelectedIcon: false,
      segments: options
          .map(
            (option) => ButtonSegment<T>(
              value: option.value,
              label: Text(option.label, overflow: TextOverflow.ellipsis),
              icon: option.icon != null ? Icon(option.icon) : null,
            ),
          )
          .toList(),
      selected: {selected},
      onSelectionChanged: (selection) {
        if (selection.isNotEmpty) {
          onChanged(selection.first);
        }
      },
    );
  }
}
