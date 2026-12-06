import 'package:my_expense_book/data/local/storage_manifest.dart';

/// Contract for private, crash-safe local JSON storage.
abstract interface class StorageService {
  /// Initializes storage directories, runs startup crash recovery, and
  /// ensures `manifest.json` exists and is migrated to the current schema.
  Future<void> initialize();

  /// Reads the root [StorageManifest].
  Future<StorageManifest> readManifest();

  /// Atomically writes [manifest] to `manifest.json`.
  Future<void> writeManifest(StorageManifest manifest);

  /// Reads a JSON object at [relativePath].
  ///
  /// Returns `null` if the file does not exist. Throws `StorageException` if
  /// the file contains invalid JSON, is not a JSON object, or cannot be read.
  Future<Map<String, dynamic>?> readJson(String relativePath);

  /// Reads a JSON object at [relativePath], throwing `StorageException` with
  /// `StorageErrorType.fileNotFound` if the file is missing.
  Future<Map<String, dynamic>> readJsonRequired(String relativePath);

  /// Atomically writes [data] as formatted JSON to [relativePath].
  Future<void> writeJson(String relativePath, Map<String, dynamic> data);

  /// Atomically commits multiple JSON files using a write-ahead recovery journal.
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes);

  /// Deletes the file at [relativePath] if it exists.
  Future<void> deleteFile(String relativePath);

  /// Returns `true` if a file exists at [relativePath].
  Future<bool> exists(String relativePath);

  /// Attempts to recover [relativePath] from its last-known-valid snapshot.
  ///
  /// Returns the recovered JSON object, or `null` if no snapshot exists.
  Future<Map<String, dynamic>?> recoverFromSnapshot(String relativePath);

  /// Reads the monthly transaction partition for [year] and [month].
  Future<Map<String, dynamic>?> readTransactionPartition(int year, int month);

  /// Atomically writes the monthly transaction partition for [year] and [month]
  /// and updates the manifest partition index.
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  );

  /// Lists all existing monthly transaction partition keys (`YYYY-MM`), sorted.
  Future<List<String>> listTransactionPartitions();
}
