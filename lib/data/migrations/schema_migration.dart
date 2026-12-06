import 'package:my_expense_book/core/errors/storage_exception.dart';

/// Contract for a single forward schema migration step (`fromVersion` -> `toVersion`).
abstract interface class SchemaMigration {
  int get fromVersion;
  int get toVersion;
  Future<Map<String, dynamic>> migrate(Map<String, dynamic> data);
}

/// Runs sequential forward schema migrations without silent data loss.
class SchemaMigrationRunner {
  const SchemaMigrationRunner({this.migrations = const []});

  final List<SchemaMigration> migrations;

  /// Migrates [data] from [currentVersion] to [targetVersion].
  ///
  /// Throws [StorageException] with [StorageErrorType.schemaMismatch] on
  /// downgrade attempts or [StorageErrorType.migrationFailed] if a step is missing
  /// or throws.
  Future<Map<String, dynamic>> migrateTo({
    required Map<String, dynamic> data,
    required int currentVersion,
    required int targetVersion,
  }) async {
    if (currentVersion < 1 || targetVersion < 1) {
      throw const StorageException(
        type: StorageErrorType.schemaMismatch,
        message: 'Schema versions must be positive integers.',
      );
    }
    if (currentVersion > targetVersion) {
      throw StorageException(
        type: StorageErrorType.schemaMismatch,
        message:
            'Cannot downgrade schema from version $currentVersion to $targetVersion.',
      );
    }
    if (currentVersion == targetVersion) {
      return Map<String, dynamic>.from(data);
    }

    var working = Map<String, dynamic>.from(data);
    var version = currentVersion;

    while (version < targetVersion) {
      final step = _findMigration(version);
      if (step == null) {
        throw StorageException(
          type: StorageErrorType.migrationFailed,
          message: 'Missing schema migration from version $version.',
        );
      }
      if (step.toVersion <= version || step.toVersion > targetVersion) {
        throw StorageException(
          type: StorageErrorType.migrationFailed,
          message:
              'Invalid migration target ${step.toVersion} from version $version.',
        );
      }

      try {
        working = await step.migrate(Map<String, dynamic>.from(working));
        working['schemaVersion'] = step.toVersion;
        version = step.toVersion;
      } catch (error, stackTrace) {
        if (error is StorageException) rethrow;
        throw StorageException(
          type: StorageErrorType.migrationFailed,
          message:
              'Migration from v$version to v${step.toVersion} failed: $error',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    return working;
  }

  SchemaMigration? _findMigration(int fromVersion) {
    for (final migration in migrations) {
      if (migration.fromVersion == fromVersion) {
        return migration;
      }
    }
    return null;
  }
}
