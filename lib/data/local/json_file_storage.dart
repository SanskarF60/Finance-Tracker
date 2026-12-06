import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/data/local/backup_exclusion.dart';
import 'package:my_expense_book/data/local/file_io_adapter.dart';
import 'package:my_expense_book/data/local/serialized_task_queue.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/storage_path_validator.dart';
import 'package:my_expense_book/data/local/storage_service.dart';
import 'package:my_expense_book/data/local/write_ahead_journal.dart';
import 'package:my_expense_book/data/migrations/schema_migration.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

/// Private, crash-safe local JSON storage engine.
class JsonFileStorage implements StorageService {
  JsonFileStorage({
    Future<Directory> Function()? baseDirectoryProvider,
    FileIoAdapter io = const LocalFileIoAdapter(),
    BackupExclusionService backupExclusion =
        const PlatformBackupExclusionService(),
    SchemaMigrationRunner migrationRunner = const SchemaMigrationRunner(),
    int targetSchemaVersion = StorageManifest.currentSchemaVersion,
    Uuid uuid = const Uuid(),
  }) : _baseDirectoryProvider =
           baseDirectoryProvider ?? _defaultBaseDirectoryProvider,
       _io = io,
       _backupExclusion = backupExclusion,
       _migrationRunner = migrationRunner,
       _targetSchemaVersion = targetSchemaVersion,
       _uuid = uuid;

  static const String manifestPath = 'manifest.json';
  static const String _transactionsDir = 'transactions';
  static const String _tmpDir = '.tmp';
  static const String _snapshotsDir = '.snapshots';
  static const String _journalDir = '.journal';
  static const String _journalFile = '.journal/pending_batch.json';

  static const JsonEncoder _encoder = JsonEncoder.withIndent('  ');

  final Future<Directory> Function() _baseDirectoryProvider;
  final FileIoAdapter _io;
  final BackupExclusionService _backupExclusion;
  final SchemaMigrationRunner _migrationRunner;
  final int _targetSchemaVersion;
  final Uuid _uuid;
  final SerializedTaskQueue _queue = SerializedTaskQueue();

  String? _rootPath;
  bool _initialized = false;

  static Future<Directory> _defaultBaseDirectoryProvider() async {
    final supportDir = await getApplicationSupportDirectory();
    return Directory(p.join(supportDir.path, 'my_expense_book'));
  }

  /// Exposes the resolved root directory path after [initialize].
  String get rootPath {
    final path = _rootPath;
    if (path == null) {
      throw const StorageException(
        type: StorageErrorType.ioError,
        message: 'Storage has not been initialized yet.',
      );
    }
    return path;
  }

  @override
  Future<void> initialize() {
    return _queue.enqueue(() async {
      final rootDir = await _baseDirectoryProvider();
      _rootPath = rootDir.path;

      await _runIo(() async {
        await _io.ensureDirectory(rootDir.path);
        await _io.ensureDirectory(p.join(rootDir.path, _transactionsDir));
        await _io.ensureDirectory(p.join(rootDir.path, _tmpDir));
        await _io.ensureDirectory(p.join(rootDir.path, _snapshotsDir));
        await _io.ensureDirectory(p.join(rootDir.path, _journalDir));
      }, path: rootDir.path);

      await _backupExclusion.excludeFromBackup(rootDir.path);

      await _recoverPendingJournal();
      await _cleanupTmpDirectory();

      final manifestAbs = _resolve(manifestPath);
      final manifestExists = await _runIo(
        () => _io.fileExists(manifestAbs),
        path: manifestPath,
      );

      if (!manifestExists) {
        final now = DateTime.now().toUtc();
        final initial = StorageManifest(
          schemaVersion: _targetSchemaVersion,
          createdAt: now,
          updatedAt: now,
        );
        await _writeJsonInternal(manifestPath, initial.toJson());
      } else {
        final rawManifest = await _readJsonInternal(manifestPath);
        if (rawManifest == null) {
          throw const StorageException(
            type: StorageErrorType.fileNotFound,
            message: 'Manifest disappeared during initialization.',
            path: manifestPath,
          );
        }

        // Validate structure before migration so corrupted manifests are never
        // silently reset or overwritten.
        final parsed = StorageManifest.fromJson(rawManifest);

        if (parsed.schemaVersion != _targetSchemaVersion) {
          final migrated = await _migrationRunner.migrateTo(
            data: rawManifest,
            currentVersion: parsed.schemaVersion,
            targetVersion: _targetSchemaVersion,
          );
          StorageManifest.fromJson(migrated);
          migrated['updatedAt'] = DateTime.now().toUtc().toIso8601String();
          await _writeJsonInternal(manifestPath, migrated);
        }
      }

      _initialized = true;
    });
  }

  @override
  Future<StorageManifest> readManifest() async {
    _ensureInitialized();
    final json = await readJsonRequired(manifestPath);
    return StorageManifest.fromJson(json);
  }

  @override
  Future<void> writeManifest(StorageManifest manifest) {
    _ensureInitialized();
    return writeJson(manifestPath, manifest.toJson());
  }

  @override
  Future<Map<String, dynamic>?> readJson(String relativePath) {
    _ensureInitialized();
    return _queue.enqueue(() => _readJsonInternal(relativePath));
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
  Future<void> writeJson(String relativePath, Map<String, dynamic> data) {
    _ensureInitialized();
    return _queue.enqueue(() => _writeJsonInternal(relativePath, data));
  }

  @override
  Future<void> writeBatch(Map<String, Map<String, dynamic>> writes) {
    _ensureInitialized();
    if (writes.isEmpty) return Future<void>.value();

    return _queue.enqueue(() async {
      // 1. Validate all paths and encode/validate all JSON payloads up front.
      final encodedPayloads = <String, String>{};
      for (final entry in writes.entries) {
        _resolve(entry.key);
        encodedPayloads[entry.key] = _encodeAndValidate(entry.value, entry.key);
      }

      final batchId = _uuid.v4();
      final journalEntries = <JournalEntry>[];

      // 2. Snapshot existing valid files and stage new payloads into .tmp/.
      for (final entry in encodedPayloads.entries) {
        final relPath = entry.key;
        final absPath = _resolve(relPath);
        final hadOriginal = await _runIo(
          () => _io.fileExists(absPath),
          path: relPath,
        );

        if (hadOriginal) {
          await _snapshotIfValid(relPath);
        }

        final stagedRel = '$_tmpDir/$batchId-${_sanitizeKey(relPath)}.tmp';
        final stagedAbs = _resolve(stagedRel, allowInternal: true);
        await _writeAndValidateTemp(stagedAbs, entry.value, relPath);

        journalEntries.add(
          JournalEntry(
            relativePath: relPath,
            stagedRelativePath: stagedRel,
            hadOriginal: hadOriginal,
          ),
        );
      }

      // 3. Persist write-ahead journal in `prepared` phase.
      var journal = WriteAheadJournal(
        batchId: batchId,
        phase: JournalPhase.prepared,
        entries: journalEntries,
        createdAt: DateTime.now().toUtc(),
      );
      await _writeInternalJson(_journalFile, journal.toJson());

      // 4. Transition journal to `committing` before mutating live targets.
      journal = journal.copyWith(phase: JournalPhase.committing);
      await _writeInternalJson(_journalFile, journal.toJson());

      // 5. Atomically rename each staged file into place.
      for (final item in journal.entries) {
        final stagedAbs = _resolve(
          item.stagedRelativePath,
          allowInternal: true,
        );
        final targetAbs = _resolve(item.relativePath);
        await _runIo(
          () => _io.renameFile(stagedAbs, targetAbs),
          path: item.relativePath,
        );
      }

      // 6. Clear journal once all targets are committed.
      await _runIo(
        () => _io.deleteFile(_resolve(_journalFile, allowInternal: true)),
        path: _journalFile,
      );
    });
  }

  @override
  Future<void> deleteFile(String relativePath) {
    _ensureInitialized();
    return _queue.enqueue(() async {
      final absPath = _resolve(relativePath);
      await _runIo(() => _io.deleteFile(absPath), path: relativePath);
    });
  }

  @override
  Future<bool> exists(String relativePath) {
    _ensureInitialized();
    return _queue.enqueue(() async {
      final absPath = _resolve(relativePath);
      return _runIo(() => _io.fileExists(absPath), path: relativePath);
    });
  }

  @override
  Future<Map<String, dynamic>?> recoverFromSnapshot(String relativePath) {
    _ensureInitialized();
    return _queue.enqueue(() async {
      _resolve(relativePath);
      final snapAbs = _snapshotAbsPath(relativePath);
      final snapExists = await _runIo(
        () => _io.fileExists(snapAbs),
        path: relativePath,
      );
      if (!snapExists) return null;

      final contents = await _runIo(
        () => _io.readAsString(snapAbs),
        path: relativePath,
      );
      final parsed = _decodeJsonObject(contents, relativePath);
      await _writeJsonInternal(relativePath, parsed);
      return parsed;
    });
  }

  @override
  Future<Map<String, dynamic>?> readTransactionPartition(int year, int month) {
    return readJson(_partitionRelativePath(year, month));
  }

  @override
  Future<void> writeTransactionPartition(
    int year,
    int month,
    Map<String, dynamic> data,
  ) async {
    _ensureInitialized();
    final key = partitionKey(year, month);
    final relPath = _partitionRelativePath(year, month);

    await _queue.enqueue(() async {
      final rawManifest = await _readJsonInternal(manifestPath);
      if (rawManifest == null) {
        throw const StorageException(
          type: StorageErrorType.fileNotFound,
          message: 'Manifest not found.',
          path: manifestPath,
        );
      }
      final manifest = StorageManifest.fromJson(rawManifest);
      final partitions = Set<String>.from(manifest.transactionPartitions)
        ..add(key);
      final sorted = partitions.toList()..sort();

      final updatedManifest = manifest.copyWith(
        transactionPartitions: sorted,
        updatedAt: DateTime.now().toUtc(),
      );

      await _writeJsonInternal(relPath, data);
      await _writeJsonInternal(manifestPath, updatedManifest.toJson());
    });
  }

  @override
  Future<List<String>> listTransactionPartitions() async {
    _ensureInitialized();
    final dirPath = p.join(rootPath, _transactionsDir);
    final files = await _runIo(
      () => _io.listFileNames(dirPath),
      path: _transactionsDir,
    );
    final keys =
        files
            .where((name) => name.endsWith('.json'))
            .map((name) => name.substring(0, name.length - 5))
            .toList()
          ..sort();
    return keys;
  }

  static String partitionKey(int year, int month) {
    if (month < 1 || month > 12) {
      throw RangeError.range(month, 1, 12, 'month');
    }
    final monthStr = month.toString().padLeft(2, '0');
    return '$year-$monthStr';
  }

  static String _partitionRelativePath(int year, int month) {
    return '$_transactionsDir/${partitionKey(year, month)}.json';
  }

  void _ensureInitialized() {
    if (!_initialized || _rootPath == null) {
      throw const StorageException(
        type: StorageErrorType.ioError,
        message: 'JsonFileStorage.initialize() must be called before use.',
      );
    }
  }

  String _resolve(String relativePath, {bool allowInternal = false}) {
    return StoragePathValidator.resolveSafePath(
      rootPath,
      relativePath,
      allowInternal: allowInternal,
    );
  }

  Future<Map<String, dynamic>?> _readJsonInternal(String relativePath) async {
    final absPath = _resolve(relativePath);
    final fileExists = await _runIo(
      () => _io.fileExists(absPath),
      path: relativePath,
    );
    if (!fileExists) return null;

    final contents = await _runIo(
      () => _io.readAsString(absPath),
      path: relativePath,
    );
    return _decodeJsonObjectAsync(contents, relativePath);
  }

  Future<void> _writeJsonInternal(
    String relativePath,
    Map<String, dynamic> data,
  ) async {
    final absPath = _resolve(relativePath);
    final encoded = _encodeAndValidate(data, relativePath);

    final hadOriginal = await _runIo(
      () => _io.fileExists(absPath),
      path: relativePath,
    );
    if (hadOriginal) {
      await _snapshotIfValid(relativePath);
    }

    final tmpAbs = _resolve(
      '$_tmpDir/${_uuid.v4()}-${_sanitizeKey(relativePath)}.tmp',
      allowInternal: true,
    );

    await _writeAndValidateTemp(tmpAbs, encoded, relativePath);
    await _runIo(() => _io.renameFile(tmpAbs, absPath), path: relativePath);
  }

  Future<void> _writeInternalJson(
    String internalRelPath,
    Map<String, dynamic> data,
  ) async {
    final absPath = _resolve(internalRelPath, allowInternal: true);
    final tmpAbs = '$absPath.tmp';
    final encoded = _encodeAndValidate(data, internalRelPath);
    await _writeAndValidateTemp(tmpAbs, encoded, internalRelPath);
    await _runIo(() => _io.renameFile(tmpAbs, absPath), path: internalRelPath);
  }

  Future<void> _writeAndValidateTemp(
    String tmpAbsPath,
    String encodedJson,
    String logicalPath,
  ) async {
    await _runIo(
      () => _io.writeStringAndFlush(tmpAbsPath, encodedJson),
      path: logicalPath,
    );
    final written = await _runIo(
      () => _io.readAsString(tmpAbsPath),
      path: logicalPath,
    );
    _decodeJsonObject(written, logicalPath);
  }

  Future<void> _snapshotIfValid(String relativePath) async {
    final absPath = _resolve(relativePath);
    try {
      final current = await _io.readAsString(absPath);
      _decodeJsonObject(current, relativePath);
      final snapAbs = _snapshotAbsPath(relativePath);
      final snapTmp = '$snapAbs.tmp';
      await _runIo(
        () => _io.writeStringAndFlush(snapTmp, current),
        path: relativePath,
      );
      await _runIo(() => _io.renameFile(snapTmp, snapAbs), path: relativePath);
    } on StorageException {
      // Do not overwrite an existing valid snapshot with corrupted data.
    }
  }

  Future<void> _recoverPendingJournal() async {
    final journalAbs = _resolve(_journalFile, allowInternal: true);
    final exists = await _runIo(
      () => _io.fileExists(journalAbs),
      path: _journalFile,
    );
    if (!exists) return;

    final raw = await _runIo(
      () => _io.readAsString(journalAbs),
      path: _journalFile,
    );
    final journalJson = _decodeJsonObject(raw, _journalFile);
    final journal = WriteAheadJournal.fromJson(journalJson);

    if (journal.phase == JournalPhase.prepared) {
      // Crashed before committing any target files: discard staged files.
      for (final entry in journal.entries) {
        final stagedAbs = _resolve(
          entry.stagedRelativePath,
          allowInternal: true,
        );
        await _runIo(() => _io.deleteFile(stagedAbs), path: entry.relativePath);
      }
    } else {
      // Crashed during commit phase: complete if all staged/target files are
      // available; otherwise roll back from snapshots.
      var canComplete = true;
      for (final entry in journal.entries) {
        final stagedAbs = _resolve(
          entry.stagedRelativePath,
          allowInternal: true,
        );
        final targetAbs = _resolve(entry.relativePath);
        final stagedExists = await _runIo(
          () => _io.fileExists(stagedAbs),
          path: entry.relativePath,
        );
        final targetExists = await _runIo(
          () => _io.fileExists(targetAbs),
          path: entry.relativePath,
        );
        if (!stagedExists && !targetExists) {
          canComplete = false;
          break;
        }
      }

      if (canComplete) {
        for (final entry in journal.entries) {
          final stagedAbs = _resolve(
            entry.stagedRelativePath,
            allowInternal: true,
          );
          final stagedExists = await _runIo(
            () => _io.fileExists(stagedAbs),
            path: entry.relativePath,
          );
          if (stagedExists) {
            final targetAbs = _resolve(entry.relativePath);
            await _runIo(
              () => _io.renameFile(stagedAbs, targetAbs),
              path: entry.relativePath,
            );
          }
        }
      } else {
        for (final entry in journal.entries) {
          final targetAbs = _resolve(entry.relativePath);
          final snapAbs = _snapshotAbsPath(entry.relativePath);
          final snapExists = await _runIo(
            () => _io.fileExists(snapAbs),
            path: entry.relativePath,
          );
          if (entry.hadOriginal && snapExists) {
            final snapData = await _runIo(
              () => _io.readAsString(snapAbs),
              path: entry.relativePath,
            );
            await _runIo(
              () => _io.writeStringAndFlush(targetAbs, snapData),
              path: entry.relativePath,
            );
          } else if (!entry.hadOriginal) {
            await _runIo(
              () => _io.deleteFile(targetAbs),
              path: entry.relativePath,
            );
          }
        }
      }
    }

    await _runIo(() => _io.deleteFile(journalAbs), path: _journalFile);
  }

  Future<void> _cleanupTmpDirectory() async {
    final tmpDirPath = p.join(rootPath, _tmpDir);
    final names = await _runIo(
      () => _io.listFileNames(tmpDirPath),
      path: _tmpDir,
    );
    for (final name in names) {
      await _runIo(
        () => _io.deleteFile(p.join(tmpDirPath, name)),
        path: '$_tmpDir/$name',
      );
    }
  }

  String _snapshotAbsPath(String relativePath) {
    final key = _sanitizeKey(relativePath);
    return p.join(rootPath, _snapshotsDir, '$key.bak.json');
  }

  String _sanitizeKey(String relativePath) {
    return base64Url.encode(utf8.encode(relativePath)).replaceAll('=', '');
  }

  String _encodeAndValidate(Map<String, dynamic> data, String path) {
    try {
      return _encoder.convert(data);
    } catch (error, stackTrace) {
      throw StorageException(
        type: StorageErrorType.invalidJson,
        message: 'Failed to encode JSON payload: $error',
        path: path,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<Map<String, dynamic>> _decodeJsonObjectAsync(
    String raw,
    String path,
  ) async {
    if (raw.length <= 65536) {
      return _decodeJsonObject(raw, path);
    }
    try {
      final decoded = await Isolate.run(() => jsonDecode(raw));
      if (decoded is! Map<String, dynamic>) {
        throw StorageException(
          type: StorageErrorType.invalidJson,
          message: 'Expected top-level JSON object.',
          path: path,
        );
      }
      return decoded;
    } on FormatException catch (error, stackTrace) {
      throw StorageException(
        type: StorageErrorType.invalidJson,
        message: 'Invalid JSON syntax: ${error.message}',
        path: path,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Map<String, dynamic> _decodeJsonObject(String raw, String path) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw StorageException(
          type: StorageErrorType.invalidJson,
          message: 'Expected top-level JSON object.',
          path: path,
        );
      }
      return decoded;
    } on FormatException catch (error, stackTrace) {
      throw StorageException(
        type: StorageErrorType.invalidJson,
        message: 'Invalid JSON syntax: ${error.message}',
        path: path,
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  Future<T> _runIo<T>(
    Future<T> Function() action, {
    required String path,
  }) async {
    try {
      return await action();
    } on StorageException {
      rethrow;
    } on FileSystemException catch (error, stackTrace) {
      throw classifyFileSystemException(
        error,
        path: path,
        stackTrace: stackTrace,
      );
    }
  }
}
