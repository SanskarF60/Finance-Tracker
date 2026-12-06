import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/data/repositories/json_repositories.dart';
import 'package:my_expense_book/domain/entities/entities.dart';
import 'package:pointycastle/export.dart';

class BackupException implements Exception {
  const BackupException(this.message);
  final String message;

  @override
  String toString() => 'BackupException: $message';
}

class BackupMetadata {
  const BackupMetadata({
    required this.id,
    required this.createdAt,
    required this.schemaVersion,
    required this.byteSize,
    required this.encrypted,
    required this.isRecoverySnapshot,
    required this.bookCount,
    required this.accountCount,
    required this.ledgerCount,
    required this.transactionCount,
    required this.budgetCount,
    required this.contactCount,
    required this.recurringRuleCount,
    required this.accountingEntryCount,
    this.label,
  });

  final String id;
  final DateTime createdAt;
  final int schemaVersion;
  final int byteSize;
  final bool encrypted;
  final bool isRecoverySnapshot;
  final int bookCount;
  final int accountCount;
  final int ledgerCount;
  final int transactionCount;
  final int budgetCount;
  final int contactCount;
  final int recurringRuleCount;
  final int accountingEntryCount;
  final String? label;

  Map<String, dynamic> toJson() => {
    'id': id,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'schemaVersion': schemaVersion,
    'byteSize': byteSize,
    'encrypted': encrypted,
    'isRecoverySnapshot': isRecoverySnapshot,
    'bookCount': bookCount,
    'accountCount': accountCount,
    'ledgerCount': ledgerCount,
    'transactionCount': transactionCount,
    'budgetCount': budgetCount,
    'contactCount': contactCount,
    'recurringRuleCount': recurringRuleCount,
    'accountingEntryCount': accountingEntryCount,
    'label': label,
  };

  factory BackupMetadata.fromJson(Map<String, dynamic> json) {
    return BackupMetadata(
      id: json['id'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String).toUtc(),
      schemaVersion: json['schemaVersion'] as int,
      byteSize: json['byteSize'] as int,
      encrypted: (json['encrypted'] as bool?) ?? false,
      isRecoverySnapshot: (json['isRecoverySnapshot'] as bool?) ?? false,
      bookCount: (json['bookCount'] as int?) ?? 0,
      accountCount: (json['accountCount'] as int?) ?? 0,
      ledgerCount: (json['ledgerCount'] as int?) ?? 0,
      transactionCount: (json['transactionCount'] as int?) ?? 0,
      budgetCount: (json['budgetCount'] as int?) ?? 0,
      contactCount: (json['contactCount'] as int?) ?? 0,
      recurringRuleCount: (json['recurringRuleCount'] as int?) ?? 0,
      accountingEntryCount: (json['accountingEntryCount'] as int?) ?? 0,
      label: json['label'] as String?,
    );
  }
}

class ValidatedBackupData {
  const ValidatedBackupData({
    required this.books,
    required this.ledgers,
    required this.accounts,
    required this.transactions,
    required this.budgets,
    required this.contacts,
    required this.recurringRules,
    required this.accountingEntries,
    required this.settings,
  });

  final List<FinanceBook> books;
  final List<Ledger> ledgers;
  final List<Account> accounts;
  final List<Transaction> transactions;
  final List<Budget> budgets;
  final List<Contact> contacts;
  final List<RecurringRule> recurringRules;
  final List<AccountingEntry> accountingEntries;
  final AppSettings settings;
}

class BackupPreview {
  const BackupPreview({
    required this.metadata,
    required this.data,
    required this.rawEnvelope,
  });

  final BackupMetadata metadata;
  final ValidatedBackupData data;
  final Map<String, dynamic> rawEnvelope;
}

/// Offline-first backup, encryption, validation, snapshot, and transactional
/// restore service.
///
/// Uses established cryptographic primitives from `pointycastle` (PBKDF2-HMAC-SHA256
/// + AES-256-GCM) and `crypto` (SHA-256). Never uploads data off-device.
class BackupService {
  const BackupService(this._storage);

  final StorageService _storage;

  static const String formatId = 'my_expense_book_backup';
  static const int maxBackupBytes = 50 * 1024 * 1024; // 50 MB
  static const int kdfIterations = 65536;
  static const String _indexFile = 'backups/index.json';

  String _backupFilePath(String id) => 'backups/$id.json';

  /// Reads all current financial entities from [_storage] and builds an
  /// integrity-checked backup envelope (optionally encrypted with [password]).
  Future<({String jsonText, BackupMetadata metadata})> buildBackupJson({
    String? password,
    bool isRecoverySnapshot = false,
    String? label,
  }) async {
    final books = await JsonFinanceBookRepository(_storage).getAll();
    final ledgers = await JsonLedgerRepository(_storage).getAll();
    final accounts = await JsonAccountRepository(_storage).getAll();
    final transactions = await JsonTransactionRepository(_storage).getAll();
    final budgets = await JsonBudgetRepository(_storage).getAll();
    final contacts = await JsonContactRepository(_storage).getAll();
    final recurringRules = await JsonRecurringRuleRepository(_storage).getAll();
    final accountingEntries = await JsonAccountingEntryRepository(
      _storage,
    ).getAll();
    final settings = await JsonAppSettingsRepository(_storage).get();

    final now = DateTime.now().toUtc();
    final id =
        '${isRecoverySnapshot ? 'snapshot' : 'backup'}_${now.microsecondsSinceEpoch}';

    final payloadMap = <String, dynamic>{
      'books': books.map((e) => e.toJson()).toList(),
      'ledgers': ledgers.map((e) => e.toJson()).toList(),
      'accounts': accounts.map((e) => e.toJson()).toList(),
      'transactions': transactions.map((e) => e.toJson()).toList(),
      'budgets': budgets.map((e) => e.toJson()).toList(),
      'contacts': contacts.map((e) => e.toJson()).toList(),
      'recurringRules': recurringRules.map((e) => e.toJson()).toList(),
      'accountingEntries': accountingEntries.map((e) => e.toJson()).toList(),
      'settings': settings.toJson(),
    };

    final canonicalDataJson = jsonEncode(payloadMap);
    final integritySha256 = sha256
        .convert(utf8.encode(canonicalDataJson))
        .toString();

    final useEncryption = password != null && password.isNotEmpty;
    final counts = <String, dynamic>{
      'bookCount': books.length,
      'accountCount': accounts.length,
      'ledgerCount': ledgers.length,
      'transactionCount': transactions.length,
      'budgetCount': budgets.length,
      'contactCount': contacts.length,
      'recurringRuleCount': recurringRules.length,
      'accountingEntryCount': accountingEntries.length,
    };

    final envelope = <String, dynamic>{
      'format': formatId,
      'id': id,
      'schemaVersion': StorageManifest.currentSchemaVersion,
      'createdAt': now.toIso8601String(),
      'encrypted': useEncryption,
      'isRecoverySnapshot': isRecoverySnapshot,
      'label': label,
      'counts': counts,
      'integritySha256': integritySha256,
    };

    if (useEncryption) {
      envelope['crypto'] = await _encryptPayload(canonicalDataJson, password);
    } else {
      envelope['data'] = payloadMap;
    }

    final encoded = const JsonEncoder.withIndent('  ').convert(envelope);
    final byteSize = utf8.encode(encoded).length;

    final metadata = BackupMetadata(
      id: id,
      createdAt: now,
      schemaVersion: StorageManifest.currentSchemaVersion,
      byteSize: byteSize,
      encrypted: useEncryption,
      isRecoverySnapshot: isRecoverySnapshot,
      bookCount: books.length,
      accountCount: accounts.length,
      ledgerCount: ledgers.length,
      transactionCount: transactions.length,
      budgetCount: budgets.length,
      contactCount: contacts.length,
      recurringRuleCount: recurringRules.length,
      accountingEntryCount: accountingEntries.length,
      label: label,
    );

    return (jsonText: encoded, metadata: metadata);
  }

  /// Creates and stores a manual local backup or pre-restore recovery snapshot.
  Future<BackupMetadata> createLocalBackup({
    bool isRecoverySnapshot = false,
    String? label,
  }) async {
    final result = await buildBackupJson(
      isRecoverySnapshot: isRecoverySnapshot,
      label: label,
    );
    final decoded = jsonDecode(result.jsonText) as Map<String, dynamic>;
    await _storage.writeJson(_backupFilePath(result.metadata.id), decoded);

    final index = await listLocalBackups();
    final updated = [result.metadata, ...index];
    await _storage.writeJson(_indexFile, {
      'items': updated.map((m) => m.toJson()).toList(),
    });
    return result.metadata;
  }

  /// Lists all locally stored backups and recovery snapshots, newest first.
  Future<List<BackupMetadata>> listLocalBackups() async {
    final json = await _storage.readJson(_indexFile);
    if (json == null) return const [];
    final raw = json['items'];
    if (raw is! List) return const [];
    final list =
        raw
            .whereType<Map<String, dynamic>>()
            .map(BackupMetadata.fromJson)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  /// Reads a locally stored backup's raw JSON text.
  Future<String> readLocalBackupRaw(String id) async {
    final json = await _storage.readJsonRequired(_backupFilePath(id));
    return const JsonEncoder.withIndent('  ').convert(json);
  }

  /// Validates, optionally decrypts, migrates (v1 -> v2), and previews a
  /// backup JSON string before any live data is modified.
  Future<BackupPreview> inspectBackupAsync(String rawJson, {String? password}) {
    return Isolate.run(() => inspectBackupStatic(rawJson, password: password));
  }

  BackupPreview inspectBackup(String rawJson, {String? password}) =>
      inspectBackupStatic(rawJson, password: password);

  static BackupPreview inspectBackupStatic(String rawJson, {String? password}) {
    final byteSize = utf8.encode(rawJson).length;
    if (byteSize > maxBackupBytes) {
      throw const BackupException(
        'Backup file exceeds the maximum allowed size of 50 MB.',
      );
    }

    final dynamic decoded;
    try {
      decoded = jsonDecode(rawJson);
    } catch (_) {
      throw const BackupException('Malformed backup file: invalid JSON.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupException(
        'Malformed backup file: expected JSON object.',
      );
    }

    if (decoded['format'] != formatId) {
      throw const BackupException('Unsupported backup file format.');
    }

    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion is! int ||
        schemaVersion < 1 ||
        schemaVersion > StorageManifest.currentSchemaVersion) {
      throw BackupException(
        'Incompatible backup schema version: $schemaVersion.',
      );
    }

    final createdAtStr = decoded['createdAt'];
    if (createdAtStr is! String) {
      throw const BackupException('Backup is missing creation timestamp.');
    }
    final DateTime createdAt;
    try {
      createdAt = DateTime.parse(createdAtStr).toUtc();
    } catch (_) {
      throw const BackupException('Backup has an invalid creation timestamp.');
    }

    final encrypted = (decoded['encrypted'] as bool?) ?? false;
    Map<String, dynamic> payloadMap;
    if (encrypted) {
      if (password == null || password.isEmpty) {
        throw const BackupException(
          'This backup is password-encrypted. Enter the password to decrypt.',
        );
      }
      final cryptoObj = decoded['crypto'];
      if (cryptoObj is! Map<String, dynamic>) {
        throw const BackupException('Malformed encrypted backup header.');
      }
      final decryptedJson = _decryptPayload(cryptoObj, password);
      try {
        final parsed = jsonDecode(decryptedJson);
        if (parsed is! Map<String, dynamic>) {
          throw const BackupException(
            'Decrypted payload is not a JSON object.',
          );
        }
        payloadMap = parsed;
      } catch (e) {
        if (e is BackupException) rethrow;
        throw const BackupException('Decrypted payload is malformed.');
      }
    } else {
      final rawData = decoded['data'];
      if (rawData is! Map<String, dynamic>) {
        throw const BackupException('Backup is missing data payload.');
      }
      payloadMap = rawData;
    }

    // Verify integrity digest
    final expectedSha = decoded['integritySha256'];
    if (expectedSha is! String || expectedSha.isEmpty) {
      throw const BackupException('Backup is missing integrity checksum.');
    }
    final actualSha = sha256
        .convert(utf8.encode(jsonEncode(payloadMap)))
        .toString();
    if (actualSha != expectedSha) {
      throw const BackupException(
        'Backup integrity check failed: file may be tampered or corrupted.',
      );
    }

    // Migrate v1 -> v2 if needed
    if (schemaVersion == 1) {
      payloadMap = _migrateV1Payload(payloadMap);
    }

    final validated = _validatePayload(payloadMap);
    final metadata = BackupMetadata(
      id:
          (decoded['id'] as String?) ??
          'imported_${createdAt.microsecondsSinceEpoch}',
      createdAt: createdAt,
      schemaVersion: schemaVersion,
      byteSize: byteSize,
      encrypted: encrypted,
      isRecoverySnapshot: (decoded['isRecoverySnapshot'] as bool?) ?? false,
      bookCount: validated.books.length,
      accountCount: validated.accounts.length,
      ledgerCount: validated.ledgers.length,
      transactionCount: validated.transactions.length,
      budgetCount: validated.budgets.length,
      contactCount: validated.contacts.length,
      recurringRuleCount: validated.recurringRules.length,
      accountingEntryCount: validated.accountingEntries.length,
      label: decoded['label'] as String?,
    );

    return BackupPreview(
      metadata: metadata,
      data: validated,
      rawEnvelope: decoded,
    );
  }

  /// Validates and restores a cloud backup payload map with a pre-restore
  /// recovery snapshot and transactional rollback.
  Future<BackupMetadata> restoreFromCloudPayload(
    Map<String, dynamic> payloadMap,
  ) async {
    final validated = _validatePayload(payloadMap);
    final now = DateTime.now().toUtc();
    final preview = BackupPreview(
      metadata: BackupMetadata(
        id: 'cloud_${now.microsecondsSinceEpoch}',
        createdAt: now,
        schemaVersion: StorageManifest.currentSchemaVersion,
        byteSize: utf8.encode(jsonEncode(payloadMap)).length,
        encrypted: false,
        isRecoverySnapshot: false,
        bookCount: validated.books.length,
        accountCount: validated.accounts.length,
        ledgerCount: validated.ledgers.length,
        transactionCount: validated.transactions.length,
        budgetCount: validated.budgets.length,
        contactCount: validated.contacts.length,
        recurringRuleCount: validated.recurringRules.length,
        accountingEntryCount: validated.accountingEntries.length,
        label: 'Cloud Restore',
      ),
      data: validated,
      rawEnvelope: const {},
    );
    return restoreFromPreview(preview);
  }

  /// Creates a pre-restore recovery snapshot, then replaces all live financial
  /// records transactionally with rollback if any write fails.
  Future<BackupMetadata> restoreFromPreview(BackupPreview preview) async {
    // 1. Always create a local recovery snapshot before replacing live data
    final snapshot = await createLocalBackup(
      isRecoverySnapshot: true,
      label: 'Pre-restore snapshot',
    );
    final snapshotRaw = await readLocalBackupRaw(snapshot.id);
    final snapshotPreview = inspectBackup(snapshotRaw);

    try {
      await _applyValidatedData(preview.data);
      return snapshot;
    } catch (e) {
      // 2. Roll back to pre-restore snapshot on any failure
      try {
        await _applyValidatedData(snapshotPreview.data);
      } catch (_) {}
      throw BackupException(
        'Restore failed and was rolled back to the recovery snapshot: $e',
      );
    }
  }

  Future<void> _applyValidatedData(ValidatedBackupData data) async {
    final existingPartitions = await _storage.listTransactionPartitions();
    final groupedTxs = <String, List<Map<String, dynamic>>>{};
    for (final tx in data.transactions) {
      final key =
          '${tx.transactionDate.year}-${tx.transactionDate.month.toString().padLeft(2, '0')}';
      groupedTxs.putIfAbsent(key, () => []).add(tx.toJson());
    }

    final writes = <String, Map<String, dynamic>>{
      JsonFinanceBookRepository.fileName: {
        'items': data.books.map((e) => e.toJson()).toList(),
      },
      JsonLedgerRepository.fileName: {
        'items': data.ledgers.map((e) => e.toJson()).toList(),
      },
      JsonAccountRepository.fileName: {
        'items': data.accounts.map((e) => e.toJson()).toList(),
      },
      JsonBudgetRepository.fileName: {
        'items': data.budgets.map((e) => e.toJson()).toList(),
      },
      JsonContactRepository.fileName: {
        'items': data.contacts.map((e) => e.toJson()).toList(),
      },
      JsonRecurringRuleRepository.fileName: {
        'items': data.recurringRules.map((e) => e.toJson()).toList(),
      },
      JsonAccountingEntryRepository.fileName: {
        'items': data.accountingEntries.map((e) => e.toJson()).toList(),
      },
      JsonAppSettingsRepository.fileName: data.settings.toJson(),
    };

    for (final entry in groupedTxs.entries) {
      writes['transactions/${entry.key}.json'] = {'items': entry.value};
    }

    // Clear stale partitions that are no longer present in the restored data
    for (final oldKey in existingPartitions) {
      if (!groupedTxs.containsKey(oldKey)) {
        writes['transactions/$oldKey.json'] = {'items': const <dynamic>[]};
      }
    }

    final currentManifest = await _storage.readManifest();
    final updatedManifest = currentManifest.copyWith(
      schemaVersion: StorageManifest.currentSchemaVersion,
      transactionPartitions: groupedTxs.keys.toList()..sort(),
      updatedAt: DateTime.now().toUtc(),
    );
    writes['manifest.json'] = updatedManifest.toJson();

    await _storage.writeBatch(writes);
    await _storage.writeManifest(updatedManifest);
  }

  static Map<String, dynamic> _migrateV1Payload(Map<String, dynamic> v1) {
    return {
      'books': v1['books'] ?? const <dynamic>[],
      'ledgers': v1['ledgers'] ?? const <dynamic>[],
      'accounts': v1['accounts'] ?? const <dynamic>[],
      'transactions': v1['transactions'] ?? const <dynamic>[],
      'budgets': v1['budgets'] ?? const <dynamic>[],
      'contacts': v1['contacts'] ?? const <dynamic>[],
      'recurringRules': v1['recurringRules'] ?? const <dynamic>[],
      'accountingEntries': v1['accountingEntries'] ?? const <dynamic>[],
      'settings': v1['settings'],
    };
  }

  static ValidatedBackupData _validatePayload(Map<String, dynamic> map) {
    List<T> parseList<T>(
      String key,
      T Function(Map<String, dynamic>) fromJson,
    ) {
      final raw = map[key];
      if (raw is! List) {
        throw BackupException('Backup is missing valid "$key" collection.');
      }
      final out = <T>[];
      for (final item in raw) {
        if (item is! Map<String, dynamic>) {
          throw BackupException('Invalid item in "$key" collection.');
        }
        try {
          out.add(fromJson(item));
        } catch (e) {
          throw BackupException('Validation failed in "$key": $e');
        }
      }
      return out;
    }

    final rawSettings = map['settings'];
    if (rawSettings is! Map<String, dynamic>) {
      throw const BackupException('Backup is missing valid settings.');
    }
    final AppSettings settings;
    try {
      settings = AppSettings.fromJson(rawSettings);
    } catch (e) {
      throw BackupException('Invalid settings in backup: $e');
    }

    return ValidatedBackupData(
      books: parseList('books', FinanceBook.fromJson),
      ledgers: parseList('ledgers', Ledger.fromJson),
      accounts: parseList('accounts', Account.fromJson),
      transactions: parseList('transactions', Transaction.fromJson),
      budgets: parseList('budgets', Budget.fromJson),
      contacts: parseList('contacts', Contact.fromJson),
      recurringRules: parseList('recurringRules', RecurringRule.fromJson),
      accountingEntries: parseList(
        'accountingEntries',
        AccountingEntry.fromJson,
      ),
      settings: settings,
    );
  }

  Future<Map<String, dynamic>> _encryptPayload(
    String plaintext,
    String password,
  ) {
    return Isolate.run(() {
      final rng = Random.secure();
      final salt = Uint8List.fromList(
        List<int>.generate(16, (_) => rng.nextInt(256)),
      );
      final iv = Uint8List.fromList(
        List<int>.generate(12, (_) => rng.nextInt(256)),
      );
      final key = _deriveKey(password, salt, kdfIterations);

      final cipher = GCMBlockCipher(AESEngine())
        ..init(true, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
      final inputBytes = Uint8List.fromList(utf8.encode(plaintext));
      final encryptedBytes = cipher.process(inputBytes);

      return {
        'kdf': 'PBKDF2-HMAC-SHA256',
        'iterations': kdfIterations,
        'saltBase64': base64Encode(salt),
        'cipher': 'AES-256-GCM',
        'ivBase64': base64Encode(iv),
        'ciphertextBase64': base64Encode(encryptedBytes),
      };
    });
  }

  static String _decryptPayload(
    Map<String, dynamic> cryptoObj,
    String password,
  ) {
    if (cryptoObj['kdf'] != 'PBKDF2-HMAC-SHA256' ||
        cryptoObj['cipher'] != 'AES-256-GCM') {
      throw const BackupException('Unsupported encryption parameters.');
    }
    final iterations = cryptoObj['iterations'];
    final saltB64 = cryptoObj['saltBase64'];
    final ivB64 = cryptoObj['ivBase64'];
    final ctB64 = cryptoObj['ciphertextBase64'];
    if (iterations is! int ||
        iterations < 1000 ||
        saltB64 is! String ||
        ivB64 is! String ||
        ctB64 is! String) {
      throw const BackupException('Malformed encryption metadata.');
    }

    try {
      final salt = base64Decode(saltB64);
      final iv = base64Decode(ivB64);
      final ciphertext = base64Decode(ctB64);
      final key = _deriveKey(password, salt, iterations);

      final cipher = GCMBlockCipher(AESEngine())
        ..init(false, AEADParameters(KeyParameter(key), 128, iv, Uint8List(0)));
      final decrypted = cipher.process(ciphertext);
      return utf8.decode(decrypted);
    } catch (_) {
      throw const BackupException(
        'Incorrect password or tampered encrypted backup.',
      );
    }
  }

  static Uint8List _deriveKey(String password, Uint8List salt, int iterations) {
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(salt, iterations, 32));
    return derivator.process(Uint8List.fromList(utf8.encode(password)));
  }
}
