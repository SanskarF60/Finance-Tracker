import 'package:flutter/foundation.dart';

/// Central application configuration controlled in code (or via --dart-define).
class AppConfig {
  const AppConfig._();

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  /// Base URL for the My Expense Book Node.js + MongoDB backend API.
  static String get apiBaseUrl {
    const custom = _envApiBaseUrl;
    if (custom.trim().isNotEmpty) {
      final trimmed = custom.trim();
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:4000';
    }
    return 'http://localhost:4000';
  }
}
