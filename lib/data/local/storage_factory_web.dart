import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_service.dart';

/// In-memory [StorageService] fallback for Web preview builds where `dart:io`
/// is unavailable. Production iOS/Android builds use [JsonFileStorage].
class WebMemoryStorageService implements StorageService {
  StorageManifest _manifest = StorageManifest(
    schemaVersion: StorageManifest.currentSchemaVersion,
    createdAt: DateTime.now().toUtc(),
    updatedAt: DateTime.now().toUtc(),
  );
  final Map<String, Map<String, dynamic>> _files = {};

  @override
  Future<void> initialize() async {}

  @override
  Future<StorageManifest> readManifest() async => _manifest;

  @override
  Future<void> writeManifest(StorageManifest manifest) async {
    _manifest = manifest;
  }

  @override
  Future<Map<String, dynamic>?> readJson(String relativePath) async {
    if (relativePath == StorageManifest.manifestFileName) {
      return _manifest.toJson();
    }
    return _files[relativePath];
  }

  @override
  Future<Map<String, dynamic>> readJsonRequired(String relativePath) async {
    final data = await readJson(relativePath);
    if (data == null) {
      throw StorageException(
        type: StorageErrorType.fileNotFound,
        message: 'Required storage file does not exist.',
        path: relativePath,
      );
    }
    return data;
  }

  @override
  Future<void> writeJson(String relativePath, Map<String, dynamic> data) async {
    if (relativePath == StorageManifest.manifestFileName) {
      _manifest = StorageManifest.fromJson(data);
      return;
    }
    _files[relativePath] = Map<String, dynamic>.from(data);
  }

  @override
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes) async {
    for (final entry in writes.entries) {
      await writeJson(entry.key, entry.value);
    }
  }

  @override
  Future<void> deleteFile(String relativePath) async {
    _files.remove(relativePath);
  }

  @override
  Future<bool> exists(String relativePath) async =>
      _files.containsKey(relativePath);

  @override
  Future<Map<String, dynamic>?> recoverFromSnapshot(
    String relativePath,
  ) async => null;

  @override
  Future<Map<String, dynamic>?> readTransactionPartition(
    int year,
    int month,
  ) async {
    final key = StorageManifest.partitionKey(year, month);
    return _files['transactions/$key.json'];
  }

  @override
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  ) async {
    final key = StorageManifest.partitionKey(year, month);
    _files['transactions/$key.json'] = Map<String, dynamic>.from(data);
    final partitions = Set<String>.from(_manifest.transactionPartitions)
      ..add(key);
    _manifest = _manifest.copyWith(
      transactionPartitions: partitions.toList()..sort(),
      updatedAt: DateTime.now().toUtc(),
    );
  }

  @override
  Future<List<String>> listTransactionPartitions() async {
    return _manifest.transactionPartitions;
  }
}

StorageService createDefaultStorageService() => WebMemoryStorageService();
