import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:my_expense_book/app/config/app_config.dart';

/// Exception thrown when a backend API call fails or returns an error status.
class CloudApiException implements Exception {
  const CloudApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class CloudUserDto {
  const CloudUserDto({
    required this.id,
    required this.name,
    required this.email,
    required this.primaryCurrency,
    required this.createdAtIso,
    this.lastCloudSyncAt,
  });

  factory CloudUserDto.fromJson(Map<String, dynamic> json) {
    final rawSync = json['lastCloudSyncAt'] as String?;
    return CloudUserDto(
      id: (json['id'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      primaryCurrency: (json['primaryCurrency'] as String?) ?? 'INR',
      createdAtIso: (json['createdAt'] as String?) ?? '',
      lastCloudSyncAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
    );
  }

  final String id;
  final String name;
  final String email;
  final String primaryCurrency;
  final String createdAtIso;
  final DateTime? lastCloudSyncAt;
}

class CloudAuthResult {
  const CloudAuthResult({required this.token, required this.user});

  final String token;
  final CloudUserDto user;
}

class CloudSyncStatus {
  const CloudSyncStatus({this.lastCloudSyncAt, this.summary});

  final DateTime? lastCloudSyncAt;
  final Map<String, dynamic>? summary;
}

class CloudBackupDownload {
  const CloudBackupDownload({
    required this.lastCloudSyncAt,
    required this.payload,
    this.summary,
  });

  final DateTime? lastCloudSyncAt;
  final Map<String, dynamic> payload;
  final Map<String, dynamic>? summary;
}

class AppRemoteControl {
  const AppRemoteControl({
    required this.isAppEnabled,
    required this.maintenanceMessage,
  });

  final bool isAppEnabled;
  final String maintenanceMessage;
}

/// Client for the My Expense Book Node.js + MongoDB backend API.
/// Authentication and manual cloud backup sync go through this service while
/// all financial data stays local-first on the device.
class CloudApiService {
  CloudApiService({http.Client? client, String? baseUrl})
    : _client = client ?? http.Client(),
      _baseUrlOverride = baseUrl;

  final http.Client _client;
  final String? _baseUrlOverride;

  String resolveBaseUrl([String? override]) {
    final candidate = (override ?? _baseUrlOverride ?? '').trim();
    if (candidate.isNotEmpty) {
      return candidate.endsWith('/')
          ? candidate.substring(0, candidate.length - 1)
          : candidate;
    }
    return AppConfig.apiBaseUrl;
  }

  Future<AppRemoteControl> fetchAppControl({String? baseUrlOverride}) async {
    final uri = Uri.parse('${resolveBaseUrl(baseUrlOverride)}/api/app-config');
    try {
      final response = await _client
          .get(uri)
          .timeout(const Duration(seconds: 5));
      final data = _decodeResponse(response);
      return AppRemoteControl(
        isAppEnabled: (data['isAppEnabled'] as bool?) ?? true,
        maintenanceMessage:
            (data['maintenanceMessage'] as String?) ??
            'This application is currently unavailable. Please try again later.',
      );
    } on CloudApiException {
      rethrow;
    } catch (_) {
      throw CloudApiException('Unable to reach server at ${uri.origin}.');
    }
  }

  Future<CloudAuthResult> signUp({
    required String name,
    required String email,
    required String password,
    required String primaryCurrency,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse('${resolveBaseUrl(baseUrlOverride)}/api/auth/signup');
    final data = await _postJson(uri, {
      'name': name.trim(),
      'email': email.trim().toLowerCase(),
      'password': password,
      'primaryCurrency': primaryCurrency.trim().toUpperCase(),
    });
    return CloudAuthResult(
      token: (data['token'] as String?) ?? '',
      user: CloudUserDto.fromJson(
        (data['user'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<CloudAuthResult> login({
    required String email,
    required String password,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse('${resolveBaseUrl(baseUrlOverride)}/api/auth/login');
    final data = await _postJson(uri, {
      'email': email.trim().toLowerCase(),
      'password': password,
    });
    return CloudAuthResult(
      token: (data['token'] as String?) ?? '',
      user: CloudUserDto.fromJson(
        (data['user'] as Map<String, dynamic>?) ?? const {},
      ),
    );
  }

  Future<CloudSyncStatus> fetchSyncStatus({
    required String token,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse('${resolveBaseUrl(baseUrlOverride)}/api/sync/status');
    final data = await _getJson(uri, token: token);
    final rawSync = data['lastCloudSyncAt'] as String?;
    return CloudSyncStatus(
      lastCloudSyncAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
      summary: data['summary'] as Map<String, dynamic>?,
    );
  }

  Future<CloudSyncStatus> uploadBackup({
    required String token,
    required Map<String, dynamic> payload,
    required Map<String, dynamic> summary,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse('${resolveBaseUrl(baseUrlOverride)}/api/sync/upload');
    final data = await _postJson(uri, {
      'payload': payload,
      'summary': summary,
    }, token: token);
    final rawSync = data['lastCloudSyncAt'] as String?;
    return CloudSyncStatus(
      lastCloudSyncAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
      summary: data['summary'] as Map<String, dynamic>?,
    );
  }

  Future<CloudBackupDownload> downloadBackup({
    required String token,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse(
      '${resolveBaseUrl(baseUrlOverride)}/api/sync/download',
    );
    final data = await _getJson(uri, token: token);
    final rawSync = data['lastCloudSyncAt'] as String?;
    return CloudBackupDownload(
      lastCloudSyncAt: rawSync != null ? DateTime.tryParse(rawSync) : null,
      payload: (data['payload'] as Map<String, dynamic>?) ?? const {},
      summary: data['summary'] as Map<String, dynamic>?,
    );
  }

  Future<void> deleteAccount({
    required String token,
    String? baseUrlOverride,
  }) async {
    final uri = Uri.parse(
      '${resolveBaseUrl(baseUrlOverride)}/api/auth/account',
    );
    final response = await _client
        .delete(
          uri,
          headers: {
            'Accept': 'application/json',
            'Authorization': 'Bearer $token',
          },
        )
        .timeout(const Duration(seconds: 20));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw CloudApiException(
        'Failed to delete account (${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
  }

  Future<Map<String, dynamic>> _postJson(
    Uri uri,
    Map<String, dynamic> body, {
    String? token,
  }) async {
    try {
      final response = await _client
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      return _decodeResponse(response);
    } on CloudApiException {
      rethrow;
    } catch (e) {
      throw CloudApiException(
        'Unable to reach server at ${uri.origin}. Make sure the backend is running.',
      );
    }
  }

  Future<Map<String, dynamic>> _getJson(Uri uri, {String? token}) async {
    try {
      final response = await _client
          .get(
            uri,
            headers: {
              if (token != null && token.isNotEmpty)
                'Authorization': 'Bearer $token',
            },
          )
          .timeout(const Duration(seconds: 15));
      return _decodeResponse(response);
    } on CloudApiException {
      rethrow;
    } catch (_) {
      throw CloudApiException(
        'Unable to reach server at ${uri.origin}. Make sure the backend is running.',
      );
    }
  }

  Map<String, dynamic> _decodeResponse(http.Response response) {
    Map<String, dynamic> jsonMap = const {};
    if (response.body.isNotEmpty) {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        jsonMap = decoded;
      }
    }
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return jsonMap;
    }
    final err =
        (jsonMap['error'] as String?) ??
        'Request failed (${response.statusCode}).';
    throw CloudApiException(err, statusCode: response.statusCode);
  }
}
