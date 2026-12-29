/// Central application configuration controlled in code (or via --dart-define).
class AppConfig {
  const AppConfig._();

  static const String _envApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: '',
  );

  // static const String defaultProductionApiUrl = 'http://localhost:4000';
  static const String defaultProductionApiUrl =
      'https://tracker-api.f30.co.in/';

  /// Base URL for the My Expense Book Node.js + MongoDB backend API.
  static String get apiBaseUrl {
    const custom = _envApiBaseUrl;
    if (custom.trim().isNotEmpty) {
      final trimmed = custom.trim();
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    return defaultProductionApiUrl;
  }
}
