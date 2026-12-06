import 'package:my_expense_book/core/errors/storage_exception.dart';

/// Metadata manifest persisted at the root of local storage (`manifest.json`).
class StorageManifest {
  const StorageManifest({
    required this.schemaVersion,
    required this.createdAt,
    required this.updatedAt,
    this.activeBookId,
    this.transactionPartitions = const [],
  });

  static const int currentSchemaVersion = 1;
  static const String manifestFileName = 'manifest.json';

  static String partitionKey(int year, int month) {
    if (month < 1 || month > 12) {
      throw RangeError.range(month, 1, 12, 'month');
    }
    final monthStr = month.toString().padLeft(2, '0');
    return '$year-$monthStr';
  }

  final int schemaVersion;
  final String? activeBookId;
  final DateTime createdAt;
  final DateTime updatedAt;
  final List<String> transactionPartitions;

  StorageManifest copyWith({
    int? schemaVersion,
    String? activeBookId,
    bool clearActiveBookId = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    List<String>? transactionPartitions,
  }) {
    return StorageManifest(
      schemaVersion: schemaVersion ?? this.schemaVersion,
      activeBookId: clearActiveBookId
          ? null
          : (activeBookId ?? this.activeBookId),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      transactionPartitions:
          transactionPartitions ?? this.transactionPartitions,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'schemaVersion': schemaVersion,
      'activeBookId': activeBookId,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'updatedAt': updatedAt.toUtc().toIso8601String(),
      'transactionPartitions': transactionPartitions,
    };
  }

  factory StorageManifest.fromJson(Map<String, dynamic> json) {
    final rawVersion = json['schemaVersion'];
    final rawCreatedAt = json['createdAt'];
    final rawUpdatedAt = json['updatedAt'];
    final rawActiveBookId = json['activeBookId'];
    final rawPartitions = json['transactionPartitions'];

    if (rawVersion is! int || rawVersion < 1) {
      throw const StorageException(
        type: StorageErrorType.corruptedData,
        message: 'Manifest schemaVersion must be a positive integer.',
        path: 'manifest.json',
      );
    }
    if (rawCreatedAt is! String || rawUpdatedAt is! String) {
      throw const StorageException(
        type: StorageErrorType.corruptedData,
        message: 'Manifest timestamps are missing or invalid.',
        path: 'manifest.json',
      );
    }

    final DateTime? createdAt = DateTime.tryParse(rawCreatedAt);
    final DateTime? updatedAt = DateTime.tryParse(rawUpdatedAt);
    if (createdAt == null || updatedAt == null) {
      throw const StorageException(
        type: StorageErrorType.corruptedData,
        message: 'Manifest timestamps are not valid ISO-8601 dates.',
        path: 'manifest.json',
      );
    }

    if (rawActiveBookId != null && rawActiveBookId is! String) {
      throw const StorageException(
        type: StorageErrorType.corruptedData,
        message: 'Manifest activeBookId must be a string or null.',
        path: 'manifest.json',
      );
    }

    final partitions = <String>[];
    if (rawPartitions != null) {
      if (rawPartitions is! List) {
        throw const StorageException(
          type: StorageErrorType.corruptedData,
          message: 'Manifest transactionPartitions must be a list.',
          path: 'manifest.json',
        );
      }
      for (final item in rawPartitions) {
        if (item is! String) {
          throw const StorageException(
            type: StorageErrorType.corruptedData,
            message: 'Manifest transactionPartitions entries must be strings.',
            path: 'manifest.json',
          );
        }
        partitions.add(item);
      }
    }

    return StorageManifest(
      schemaVersion: rawVersion,
      activeBookId: rawActiveBookId as String?,
      createdAt: createdAt.toUtc(),
      updatedAt: updatedAt.toUtc(),
      transactionPartitions: List.unmodifiable(partitions),
    );
  }
}
