import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:my_expense_book/data/local/backup_exclusion.dart';
import 'package:my_expense_book/data/local/file_io_adapter.dart';
import 'package:my_expense_book/data/local/json_file_storage.dart';
import 'package:my_expense_book/data/local/storage_manifest.dart';
import 'package:my_expense_book/data/local/write_ahead_journal.dart';
import 'package:my_expense_book/data/migrations/schema_migration.dart';
import 'package:path/path.dart' as p;

class _RecordingBackupExclusion implements BackupExclusionService {
  final List<String> excludedPaths = [];

  @override
  Future<void> excludeFromBackup(String path) async {
    excludedPaths.add(path);
  }
}

class _FaultInjectingFileIoAdapter implements FileIoAdapter {
  _FaultInjectingFileIoAdapter(this._inner);

  final FileIoAdapter _inner;
  FileSystemException? writeException;

  @override
  Future<void> deleteFile(String path) => _inner.deleteFile(path);

  @override
  Future<void> ensureDirectory(String path) => _inner.ensureDirectory(path);

  @override
  Future<bool> fileExists(String path) => _inner.fileExists(path);

  @override
  Future<List<String>> listFileNames(String directoryPath) =>
      _inner.listFileNames(directoryPath);

  @override
  Future<String> readAsString(String path) => _inner.readAsString(path);

  @override
  Future<void> renameFile(String sourcePath, String destinationPath) =>
      _inner.renameFile(sourcePath, destinationPath);

  @override
  Future<void> writeStringAndFlush(String path, String contents) async {
    if (writeException != null) {
      throw writeException!;
    }
    return _inner.writeStringAndFlush(path, contents);
  }
}

class _V1ToV2Migration implements SchemaMigration {
  @override
  int get fromVersion => 1;

  @override
  int get toVersion => 2;

  @override
  Future<Map<String, dynamic>> migrate(Map<String, dynamic> data) async {
    return {...data, 'migratedNote': 'upgraded-from-v1'};
  }
}

void main() {
  late Directory tempDir;
  late _RecordingBackupExclusion backupExclusion;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('meb_storage_test_');
    backupExclusion = _RecordingBackupExclusion();
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  JsonFileStorage createStorage({
    FileIoAdapter io = const LocalFileIoAdapter(),
    SchemaMigrationRunner migrationRunner = const SchemaMigrationRunner(),
    int targetSchemaVersion = StorageManifest.currentSchemaVersion,
  }) {
    return JsonFileStorage(
      baseDirectoryProvider: () async =>
          Directory(p.join(tempDir.path, 'book')),
      io: io,
      backupExclusion: backupExclusion,
      migrationRunner: migrationRunner,
      targetSchemaVersion: targetSchemaVersion,
    );
  }

  test(
    'first-time initialization creates manifest, directories, and excludes backup',
    () async {
      final storage = createStorage();
      await storage.initialize();

      final manifest = await storage.readManifest();
      expect(manifest.schemaVersion, StorageManifest.currentSchemaVersion);
      expect(manifest.transactionPartitions, isEmpty);
      expect(backupExclusion.excludedPaths, [storage.rootPath]);
      expect(
        await Directory(p.join(storage.rootPath, 'transactions')).exists(),
        isTrue,
      );
    },
  );

  test('read/write round trip and monthly transaction partitioning', () async {
    final storage = createStorage();
    await storage.initialize();

    await storage.writeJson('accounts.json', {
      'items': [
        {'id': 'acc-1', 'name': 'Checking', 'openingBalanceMinor': 10000},
      ],
    });

    final accounts = await storage.readJsonRequired('accounts.json');
    expect((accounts['items'] as List).length, 1);

    await storage.writeTransactionPartition(2026, 12, {
      'partition': '2026-12',
      'transactions': [
        {'id': 'tx-1', 'amountMinor': 2500},
      ],
    });

    final txData = await storage.readTransactionPartition(2026, 12);
    expect(txData?['partition'], '2026-12');
    expect(await storage.listTransactionPartitions(), ['2026-12']);
    final manifest = await storage.readManifest();
    expect(manifest.transactionPartitions, ['2026-12']);
  });

  test('concurrent writes are serialized without corruption', () async {
    final storage = createStorage();
    await storage.initialize();

    await Future.wait(
      List.generate(20, (i) => storage.writeJson('counter.json', {'value': i})),
    );

    final result = await storage.readJsonRequired('counter.json');
    expect(result['value'], 19);
  });

  test(
    'interrupted writes clean up orphaned tmp files and preserve valid data',
    () async {
      final storage = createStorage();
      await storage.initialize();

      await storage.writeJson('books.json', {'name': 'Personal'});
      final orphanTmp = File(p.join(storage.rootPath, '.tmp', 'crashed.tmp'));
      await orphanTmp.writeAsString('{partial-json');

      final restarted = createStorage();
      await restarted.initialize();

      expect(await orphanTmp.exists(), isFalse);
      final data = await restarted.readJsonRequired('books.json');
      expect(data['name'], 'Personal');
    },
  );

  test(
    'invalid JSON throws without silent reset and recovers via snapshot',
    () async {
      final storage = createStorage();
      await storage.initialize();

      await storage.writeJson('ledgers.json', {'version': 1, 'count': 3});
      // Second write creates a snapshot of the previous valid state.
      await storage.writeJson('ledgers.json', {'version': 1, 'count': 4});

      // Externally corrupt the primary file.
      final liveFile = File(p.join(storage.rootPath, 'ledgers.json'));
      await liveFile.writeAsString('{corrupted json!!!');

      await expectLater(
        storage.readJson('ledgers.json'),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.invalidJson,
          ),
        ),
      );

      // File must NOT have been silently overwritten.
      expect(await liveFile.readAsString(), '{corrupted json!!!');

      // Explicit snapshot recovery restores last-known-valid state.
      final recovered = await storage.recoverFromSnapshot('ledgers.json');
      expect(recovered?['count'], 3);
      expect((await storage.readJsonRequired('ledgers.json'))['count'], 3);
    },
  );

  test(
    'missing files return null on readJson and throw fileNotFound on readJsonRequired',
    () async {
      final storage = createStorage();
      await storage.initialize();

      expect(await storage.readJson('does_not_exist.json'), isNull);
      await expectLater(
        storage.readJsonRequired('does_not_exist.json'),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.fileNotFound,
          ),
        ),
      );
    },
  );

  test(
    'disk-full and permission errors are classified without corrupting originals',
    () async {
      final faultIo = _FaultInjectingFileIoAdapter(const LocalFileIoAdapter());
      final storage = createStorage(io: faultIo);
      await storage.initialize();
      await storage.writeJson('safe.json', {'ok': true});

      faultIo.writeException = const FileSystemException(
        'Write failed',
        'safe.json',
        OSError('No space left on device', 28),
      );
      await expectLater(
        storage.writeJson('safe.json', {'ok': false}),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.diskFull,
          ),
        ),
      );

      faultIo.writeException = const FileSystemException(
        'Write failed',
        'safe.json',
        OSError('Permission denied', 13),
      );
      await expectLater(
        storage.writeJson('safe.json', {'ok': false}),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.permissionDenied,
          ),
        ),
      );

      faultIo.writeException = null;
      expect((await storage.readJsonRequired('safe.json'))['ok'], isTrue);
    },
  );

  test('unsafe paths are rejected', () async {
    final storage = createStorage();
    await storage.initialize();

    for (final badPath in [
      '',
      '../escape.json',
      '/etc/passwd',
      r'dir\file.json',
      '.journal/pending_batch.json',
    ]) {
      await expectLater(
        storage.readJson(badPath),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.unsafePath,
          ),
        ),
      );
    }
  });

  test(
    'schema migration upgrades v1 manifest to v2 and rejects downgrade',
    () async {
      final v1Storage = createStorage(targetSchemaVersion: 1);
      await v1Storage.initialize();

      final v2Storage = createStorage(
        targetSchemaVersion: 2,
        migrationRunner: SchemaMigrationRunner(
          migrations: [_V1ToV2Migration()],
        ),
      );
      await v2Storage.initialize();

      final rawManifest = await v2Storage.readJsonRequired('manifest.json');
      expect(rawManifest['schemaVersion'], 2);
      expect(rawManifest['migratedNote'], 'upgraded-from-v1');

      final downgradeStorage = createStorage(targetSchemaVersion: 1);
      await expectLater(
        downgradeStorage.initialize(),
        throwsA(
          isA<StorageException>().having(
            (e) => e.type,
            'type',
            StorageErrorType.schemaMismatch,
          ),
        ),
      );
    },
  );

  test(
    'multi-file writeBatch commits atomically and recovers from prepared/committing crash',
    () async {
      final storage = createStorage();
      await storage.initialize();

      await storage.writeBatch({
        'a.json': {'v': 1},
        'b.json': {'v': 1},
      });
      expect((await storage.readJsonRequired('a.json'))['v'], 1);
      expect((await storage.readJsonRequired('b.json'))['v'], 1);

      // Simulate a crash during the `prepared` phase before any live target moved.
      final stagedA = File(p.join(storage.rootPath, '.tmp', 'staged-a.tmp'));
      await stagedA.writeAsString(jsonEncode({'v': 2}));
      final journalFile = File(
        p.join(storage.rootPath, '.journal', 'pending_batch.json'),
      );
      final preparedJournal = WriteAheadJournal(
        batchId: 'batch-1',
        phase: JournalPhase.prepared,
        createdAt: DateTime.now().toUtc(),
        entries: const [
          JournalEntry(
            relativePath: 'a.json',
            stagedRelativePath: '.tmp/staged-a.tmp',
            hadOriginal: true,
          ),
        ],
      );
      await journalFile.writeAsString(jsonEncode(preparedJournal.toJson()));

      final afterPreparedCrash = createStorage();
      await afterPreparedCrash.initialize();
      expect(await journalFile.exists(), isFalse);
      expect((await afterPreparedCrash.readJsonRequired('a.json'))['v'], 1);

      // Simulate a crash during `committing` phase with staged file intact.
      await stagedA.writeAsString(jsonEncode({'v': 3}));
      await journalFile.writeAsString(
        jsonEncode(
          preparedJournal.copyWith(phase: JournalPhase.committing).toJson(),
        ),
      );

      final afterCommittingCrash = createStorage();
      await afterCommittingCrash.initialize();
      expect(await journalFile.exists(), isFalse);
      expect((await afterCommittingCrash.readJsonRequired('a.json'))['v'], 3);
    },
  );

  test('persisted data survives application restart', () async {
    final firstRun = createStorage();
    await firstRun.initialize();
    await firstRun.writeJson('settings.json', {'currency': 'USD'});

    final secondRun = createStorage();
    await secondRun.initialize();
    final settings = await secondRun.readJsonRequired('settings.json');
    expect(settings['currency'], 'USD');
  });
}
