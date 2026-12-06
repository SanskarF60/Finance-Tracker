import 'package:uuid/uuid.dart';

/// Exception thrown when a domain entity or value object violates an invariant.
class DomainValidationException implements Exception {
  const DomainValidationException({required this.field, required this.message});

  final String field;
  final String message;

  @override
  String toString() => 'DomainValidationException($field): $message';
}

/// Pure Dart validation and JSON parsing helpers for domain models.
abstract final class DomainValidators {
  static final RegExp _currencyPattern = RegExp(r'^[A-Z]{3}$');

  static String requireUuid(String value, String field) {
    final trimmed = value.trim();
    if (trimmed.isEmpty || !Uuid.isValidUUID(fromString: trimmed)) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a valid UUID.',
      );
    }
    return trimmed;
  }

  static String? optionalUuid(String? value, String field) {
    if (value == null) return null;
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    return requireUuid(trimmed, field);
  }

  static String requireNonEmpty(String value, String field) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      throw DomainValidationException(
        field: field,
        message: 'Value must not be empty.',
      );
    }
    return trimmed;
  }

  static String? optionalTrimmed(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  static String requireCurrencyCode(String value, String field) {
    final normalized = value.trim().toUpperCase();
    if (!_currencyPattern.hasMatch(normalized)) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a 3-letter ISO 4217 currency code.',
      );
    }
    return normalized;
  }

  static int requirePositiveMinor(int amountMinor, String field) {
    if (amountMinor <= 0) {
      throw DomainValidationException(
        field: field,
        message: 'Amount must be greater than zero minor units.',
      );
    }
    return amountMinor;
  }

  static int requireNonZeroMinor(int amountMinor, String field) {
    if (amountMinor == 0) {
      throw DomainValidationException(
        field: field,
        message: 'Amount must not be zero.',
      );
    }
    return amountMinor;
  }

  static int requireIntInRange(int value, int min, int max, String field) {
    if (value < min || value > max) {
      throw DomainValidationException(
        field: field,
        message: 'Value must be between $min and $max.',
      );
    }
    return value;
  }

  static void requireDateOrder(
    DateTime start,
    DateTime end,
    String startField,
    String endField,
  ) {
    if (end.isBefore(start)) {
      throw DomainValidationException(
        field: endField,
        message: '$endField cannot be earlier than $startField.',
      );
    }
  }

  static String requireStringJson(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is! String) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a string.',
      );
    }
    return value;
  }

  static String? optionalStringJson(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is! String) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a string or null.',
      );
    }
    return value;
  }

  static int requireIntJson(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value is! int) {
      throw DomainValidationException(
        field: field,
        message: 'Expected an integer.',
      );
    }
    return value;
  }

  static int? optionalIntJson(Map<String, dynamic> json, String field) {
    final value = json[field];
    if (value == null) return null;
    if (value is! int) {
      throw DomainValidationException(
        field: field,
        message: 'Expected an integer or null.',
      );
    }
    return value;
  }

  static bool requireBoolJson(
    Map<String, dynamic> json,
    String field, {
    bool? defaultValue,
  }) {
    final value = json[field];
    if (value == null && defaultValue != null) return defaultValue;
    if (value is! bool) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a boolean.',
      );
    }
    return value;
  }

  static DateTime requireDateTimeJson(Map<String, dynamic> json, String field) {
    final raw = requireStringJson(json, field);
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a valid ISO-8601 date string.',
      );
    }
    return parsed.toUtc();
  }

  static DateTime? optionalDateTimeJson(
    Map<String, dynamic> json,
    String field,
  ) {
    final raw = optionalStringJson(json, field);
    if (raw == null) return null;
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      throw DomainValidationException(
        field: field,
        message: 'Expected a valid ISO-8601 date string or null.',
      );
    }
    return parsed.toUtc();
  }

  static T requireEnumJson<T extends Enum>(
    List<T> values,
    Map<String, dynamic> json,
    String field,
  ) {
    final raw = requireStringJson(json, field);
    for (final value in values) {
      if (value.name == raw) return value;
    }
    throw DomainValidationException(
      field: field,
      message: 'Unknown enum value "$raw".',
    );
  }
}
