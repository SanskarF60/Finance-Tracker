import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:my_expense_book/data/remote/cloud_api_service.dart';

/// Platform-backed key-value storage abstraction for sensitive credentials.
abstract interface class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecureKeyValueStore implements SecureKeyValueStore {
  const FlutterSecureKeyValueStore([
    this._storage = const FlutterSecureStorage(),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Optional platform biometric authentication adapter.
abstract interface class BiometricAuthAdapter {
  Future<bool> isAvailable();
  Future<bool> authenticate({required String reason});
}

class PlatformBiometricAuthAdapter implements BiometricAuthAdapter {
  const PlatformBiometricAuthAdapter();

  static const _channel = MethodChannel('my_expense_book/biometrics');

  @override
  Future<bool> isAvailable() async {
    try {
      final result = await _channel.invokeMethod<bool>('isAvailable');
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<bool> authenticate({required String reason}) async {
    try {
      final result = await _channel.invokeMethod<bool>('authenticate', {
        'reason': reason,
      });
      return result ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Local user account profile stored in platform secure storage.
class UserAccountProfile {
  const UserAccountProfile({
    required this.name,
    required this.email,
    required this.createdAtIso,
    this.primaryCurrency = 'INR',
    this.lastCloudSyncAt,
  });

  final String name;
  final String email;
  final String createdAtIso;
  final String primaryCurrency;
  final DateTime? lastCloudSyncAt;
}

/// Current authentication & onboarding gate status.
enum AuthStatus {
  bypassed,
  needsSignUp,
  needsLogin,
  needsBiometricPrompt,
  authenticated,
}

/// Snapshot of current auth state + device biometric capability.
class AuthSnapshot {
  const AuthSnapshot({
    required this.status,
    this.profile,
    this.biometricAvailable = false,
  });

  final AuthStatus status;
  final UserAccountProfile? profile;
  final bool biometricAvailable;
}

/// Manages local user account auth (sign up, persistent session, logout/login)
/// and local app lock (biometrics + salted PIN hash in platform secure storage).
/// Never stores plaintext PINs or passwords in JSON files.
class SecurityService {
  const SecurityService({
    SecureKeyValueStore store = const FlutterSecureKeyValueStore(),
    BiometricAuthAdapter biometrics = const PlatformBiometricAuthAdapter(),
    this.cloudApi,
    this.enforceAccountAuth = false,
  }) : _store = store,
       _biometrics = biometrics;

  final SecureKeyValueStore _store;
  final BiometricAuthAdapter _biometrics;
  final CloudApiService? cloudApi;
  final bool enforceAccountAuth;

  static const String _pinHashKey = 'my_expense_book_pin_hash_v1';
  static const String _accountKey = 'my_expense_book_account_v1';
  static const String _apiBaseUrlKey = 'my_expense_book_api_url_v1';
  static const String _appControlKey = 'my_expense_book_app_control_v1';
  static const int _hashRounds = 10000;

  /// Checks the global MongoDB kill-switch (`isAppEnabled`).
  /// When offline/unreachable, falls back to the last cached value (defaulting
  /// to enabled if never fetched before, and staying blocked if previously
  /// disabled).
  Future<AppRemoteControl> checkRemoteAppControl() async {
    if (!enforceAccountAuth || cloudApi == null) {
      return const AppRemoteControl(isAppEnabled: true, maintenanceMessage: '');
    }
    try {
      final apiUrl = await getApiBaseUrlOverride();
      final remote = await cloudApi!.fetchAppControl(baseUrlOverride: apiUrl);
      try {
        await _store.write(
          _appControlKey,
          jsonEncode({
            'isAppEnabled': remote.isAppEnabled,
            'maintenanceMessage': remote.maintenanceMessage,
          }),
        );
      } on MissingPluginException {
        // Ignore in unmocked test environments.
      }
      return remote;
    } catch (_) {
      try {
        final raw = await _store.read(_appControlKey);
        if (raw != null && raw.isNotEmpty) {
          final data = jsonDecode(raw) as Map<String, dynamic>;
          return AppRemoteControl(
            isAppEnabled: (data['isAppEnabled'] as bool?) ?? true,
            maintenanceMessage:
                (data['maintenanceMessage'] as String?) ??
                'This application is currently unavailable. Please try again later.',
          );
        }
      } catch (_) {}
      return const AppRemoteControl(isAppEnabled: true, maintenanceMessage: '');
    }
  }

  Future<AuthSnapshot> getAuthSnapshot() async {
    if (!enforceAccountAuth) {
      return const AuthSnapshot(status: AuthStatus.bypassed);
    }
    try {
      final raw = await _store.read(_accountKey);
      if (raw == null || raw.isEmpty) {
        return const AuthSnapshot(status: AuthStatus.needsSignUp);
      }
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final rawSync = data['lastCloudSyncAt'] as String?;
      final profile = UserAccountProfile(
        name: (data['name'] as String?) ?? '',
        email: (data['email'] as String?) ?? '',
        createdAtIso: (data['createdAt'] as String?) ?? '',
        primaryCurrency: (data['primaryCurrency'] as String?) ?? 'INR',
        lastCloudSyncAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
      );
      final isSignedIn = (data['isSignedIn'] as bool?) ?? false;
      final biometricPrompted = (data['biometricPrompted'] as bool?) ?? false;
      final biometricAvailable = await isBiometricAvailable();

      if (!isSignedIn) {
        return AuthSnapshot(
          status: AuthStatus.needsLogin,
          profile: profile,
          biometricAvailable: biometricAvailable,
        );
      }
      if (!biometricPrompted) {
        return AuthSnapshot(
          status: AuthStatus.needsBiometricPrompt,
          profile: profile,
          biometricAvailable: biometricAvailable,
        );
      }
      return AuthSnapshot(
        status: AuthStatus.authenticated,
        profile: profile,
        biometricAvailable: biometricAvailable,
      );
    } on MissingPluginException {
      // Unmocked test environments without flutter_secure_storage plugin.
      return const AuthSnapshot(status: AuthStatus.bypassed);
    } catch (_) {
      return const AuthSnapshot(status: AuthStatus.needsSignUp);
    }
  }

  Future<UserAccountProfile> signUp({
    required String name,
    required String email,
    required String password,
    String primaryCurrency = 'INR',
  }) async {
    final trimmedName = name.trim();
    final normalizedEmail = email.trim().toLowerCase();
    final currency = primaryCurrency.trim().toUpperCase();
    if (trimmedName.isEmpty) {
      throw ArgumentError('Name is required.');
    }
    if (!normalizedEmail.contains('@') || !normalizedEmail.contains('.')) {
      throw ArgumentError('Enter a valid email address.');
    }
    if (password.length < 4) {
      throw ArgumentError('PIN must be at least 4 digits.');
    }

    String nowIso = DateTime.now().toUtc().toIso8601String();
    String? token;
    String? userId;
    DateTime? lastSync;
    if (cloudApi != null) {
      final apiUrl = await getApiBaseUrlOverride();
      final result = await cloudApi!.signUp(
        name: trimmedName,
        email: normalizedEmail,
        password: password,
        primaryCurrency: currency,
        baseUrlOverride: apiUrl,
      );
      token = result.token;
      userId = result.user.id;
      if (result.user.createdAtIso.isNotEmpty) {
        nowIso = result.user.createdAtIso;
      }
      lastSync = result.user.lastCloudSyncAt;
    }

    final payload = <String, dynamic>{
      'id': userId,
      'name': trimmedName,
      'email': normalizedEmail,
      'primaryCurrency': currency,
      'token': token,
      'passwordHash': _hashSecret(password),
      'createdAt': nowIso,
      'lastCloudSyncAt': lastSync?.toIso8601String(),
      'isSignedIn': true,
      'biometricPrompted': false,
    };
    await _store.write(_accountKey, jsonEncode(payload));
    return UserAccountProfile(
      name: trimmedName,
      email: normalizedEmail,
      createdAtIso: nowIso,
      primaryCurrency: currency,
      lastCloudSyncAt: lastSync,
    );
  }

  Future<bool> loginWithPassword({
    required String email,
    required String password,
  }) async {
    final normalizedEmail = email.trim().toLowerCase();
    final existingRaw = await _store.read(_accountKey);
    Map<String, dynamic>? existingData;
    if (existingRaw != null && existingRaw.isNotEmpty) {
      try {
        existingData = jsonDecode(existingRaw) as Map<String, dynamic>;
      } catch (_) {}
    }

    if (cloudApi != null) {
      try {
        final apiUrl = await getApiBaseUrlOverride();
        final result = await cloudApi!.login(
          email: normalizedEmail,
          password: password,
          baseUrlOverride: apiUrl,
        );
        final payload = <String, dynamic>{
          'id': result.user.id,
          'name': result.user.name,
          'email': result.user.email,
          'primaryCurrency': result.user.primaryCurrency,
          'token': result.token,
          'passwordHash': _hashSecret(password),
          'createdAt': result.user.createdAtIso,
          'lastCloudSyncAt': result.user.lastCloudSyncAt?.toIso8601String(),
          'isSignedIn': true,
          'biometricPrompted':
              (existingData?['biometricPrompted'] as bool?) ?? false,
        };
        await _store.write(_accountKey, jsonEncode(payload));
        return true;
      } on CloudApiException catch (e) {
        if (e.statusCode == 400 || e.statusCode == 401) {
          return false;
        }
        // If server is unreachable (statusCode == null), fall through to offline
        // verification if a matching local credential cache exists.
        if (existingData == null) rethrow;
      }
    }

    if (existingData == null) return false;
    final storedEmail = ((existingData['email'] as String?) ?? '')
        .toLowerCase();
    final storedHash = (existingData['passwordHash'] as String?) ?? '';
    if (storedEmail != normalizedEmail) return false;
    if (!_verifySecret(password, storedHash)) return false;
    existingData['isSignedIn'] = true;
    await _store.write(_accountKey, jsonEncode(existingData));
    return true;
  }

  Future<String?> getAuthToken() async {
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return data['token'] as String?;
    } catch (_) {
      return null;
    }
  }

  /// Obtains and persists a MongoDB JWT token for an already signed-in local
  /// account (migrating legacy local-only accounts into MongoDB if needed).
  Future<String> connectCloudWithPassword(String password) async {
    if (cloudApi == null) {
      throw const CloudApiException('Cloud API is not configured.');
    }
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) {
      throw const CloudApiException('No signed-in account found.');
    }
    final data = jsonDecode(raw) as Map<String, dynamic>;
    final email = ((data['email'] as String?) ?? '').trim().toLowerCase();
    final name = ((data['name'] as String?) ?? '').trim();
    final currency = ((data['primaryCurrency'] as String?) ?? 'INR')
        .trim()
        .toUpperCase();
    final storedHash = (data['passwordHash'] as String?) ?? '';
    final apiUrl = await getApiBaseUrlOverride();

    CloudAuthResult result;
    try {
      result = await cloudApi!.login(
        email: email,
        password: password,
        baseUrlOverride: apiUrl,
      );
    } on CloudApiException catch (e) {
      if (e.statusCode == 401 &&
          storedHash.isNotEmpty &&
          _verifySecret(password, storedHash)) {
        result = await cloudApi!.signUp(
          name: name.isEmpty ? email.split('@').first : name,
          email: email,
          password: password,
          primaryCurrency: currency,
          baseUrlOverride: apiUrl,
        );
      } else {
        rethrow;
      }
    }

    data['id'] = result.user.id;
    data['token'] = result.token;
    data['lastCloudSyncAt'] = result.user.lastCloudSyncAt?.toIso8601String();
    await _store.write(_accountKey, jsonEncode(data));
    return result.token;
  }

  Future<void> saveLastCloudSyncAt(DateTime timestamp) async {
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['lastCloudSyncAt'] = timestamp.toUtc().toIso8601String();
      await _store.write(_accountKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<String?> getApiBaseUrlOverride() async {
    try {
      return await _store.read(_apiBaseUrlKey);
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> saveApiBaseUrlOverride(String? url) async {
    final trimmed = url?.trim() ?? '';
    if (trimmed.isEmpty) {
      await _store.delete(_apiBaseUrlKey);
    } else {
      await _store.write(_apiBaseUrlKey, trimmed);
    }
  }

  Future<bool> verifyAccountPassword(String password) async {
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final storedHash = (data['passwordHash'] as String?) ?? '';
      return _verifySecret(password, storedHash);
    } catch (_) {
      return false;
    }
  }

  Future<bool> loginWithBiometrics({
    String reason = 'Log in to My Expense Book',
  }) async {
    final ok = await authenticateBiometric(reason: reason);
    if (!ok) return false;
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return false;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['isSignedIn'] = true;
      await _store.write(_accountKey, jsonEncode(data));
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> logout() async {
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['isSignedIn'] = false;
      await _store.write(_accountKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<void> markBiometricPrompted() async {
    final raw = await _store.read(_accountKey);
    if (raw == null || raw.isEmpty) return;
    try {
      final data = jsonDecode(raw) as Map<String, dynamic>;
      data['biometricPrompted'] = true;
      await _store.write(_accountKey, jsonEncode(data));
    } catch (_) {}
  }

  Future<void> clearAccount() => _store.delete(_accountKey);

  Future<void> deleteAccount() async {
    final raw = await _store.read(_accountKey);
    if (raw != null && raw.isNotEmpty) {
      final record = jsonDecode(raw) as Map<String, dynamic>;
      final token = record['cloudToken'] as String?;
      if (cloudApi != null && token != null && token.isNotEmpty) {
        await cloudApi!.deleteAccount(
          token: token,
          baseUrlOverride: record['cloudApiUrl'] as String?,
        );
      }
    }
    await clearAccount();
  }

  Future<bool> hasPin() async {
    try {
      final stored = await _store.read(_pinHashKey);
      return stored != null && stored.contains(':');
    } on MissingPluginException {
      return false;
    }
  }

  Future<void> setPin(String pin) async {
    final trimmed = pin.trim();
    if (trimmed.length < 4) {
      throw ArgumentError('PIN must be at least 4 digits.');
    }
    await _store.write(_pinHashKey, _hashSecret(trimmed));
  }

  Future<bool> verifyPin(String pin) async {
    final stored = await _store.read(_pinHashKey);
    if (stored == null) return false;
    return _verifySecret(pin.trim(), stored);
  }

  String _hashSecret(String secret) {
    final rng = Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final saltB64 = base64Encode(saltBytes);
    final digest = _stretchHash(saltBytes, secret);
    return '$saltB64:$digest';
  }

  bool _verifySecret(String secret, String stored) {
    if (!stored.contains(':')) return false;
    final parts = stored.split(':');
    if (parts.length != 2) return false;
    try {
      final saltBytes = base64Decode(parts[0]);
      final expected = parts[1];
      final actual = _stretchHash(saltBytes, secret);
      return _constantTimeEquals(actual, expected);
    } catch (_) {
      return false;
    }
  }

  Future<void> clearPin() => _store.delete(_pinHashKey);

  Future<bool> isBiometricAvailable() => _biometrics.isAvailable();

  Future<bool> authenticateBiometric({
    String reason = 'Unlock My Expense Book',
  }) => _biometrics.authenticate(reason: reason);

  /// Returns true when the app should lock upon returning from background.
  static bool shouldLockOnResume({
    required bool appLockEnabled,
    required DateTime? backgroundedAt,
    required int timeoutSeconds,
    DateTime? now,
  }) {
    if (!appLockEnabled || backgroundedAt == null) return false;
    final elapsed = (now ?? DateTime.now()).difference(backgroundedAt);
    return elapsed.inSeconds >= timeoutSeconds;
  }

  String _stretchHash(List<int> salt, String pin) {
    var current = <int>[...salt, ...utf8.encode(pin)];
    for (var i = 0; i < _hashRounds; i++) {
      current = sha256.convert(current).bytes;
    }
    return base64Encode(current);
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }
}
