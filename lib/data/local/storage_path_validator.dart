import 'package:my_expense_book/core/errors/storage_exception.dart';
import 'package:path/path.dart' as p;

/// Validates and resolves relative storage paths inside the storage root.
abstract final class StoragePathValidator {
  static final RegExp _reservedPrefix = RegExp(r'^\.(tmp|snapshots|journal)');

  /// Resolves [relativePath] under [rootDir], throwing [StorageException]
  /// with [StorageErrorType.unsafePath] on traversal, absolute paths, or
  /// reserved internal directory access.
  static String resolveSafePath(
    String rootDir,
    String relativePath, {
    bool allowInternal = false,
  }) {
    if (relativePath.isEmpty || relativePath.trim().isEmpty) {
      throw StorageException(
        type: StorageErrorType.unsafePath,
        message: 'Storage path cannot be empty.',
        path: relativePath,
      );
    }
    if (relativePath.contains('\x00') || relativePath.contains(r'\')) {
      throw StorageException(
        type: StorageErrorType.unsafePath,
        message: 'Storage path contains invalid characters.',
        path: relativePath,
      );
    }
    if (p.isAbsolute(relativePath) || relativePath.startsWith('/')) {
      throw StorageException(
        type: StorageErrorType.unsafePath,
        message: 'Absolute storage paths are not allowed.',
        path: relativePath,
      );
    }

    final segments = relativePath.split('/');
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        throw StorageException(
          type: StorageErrorType.unsafePath,
          message: 'Relative path traversal or empty segments are not allowed.',
          path: relativePath,
        );
      }
    }

    if (!allowInternal && _reservedPrefix.hasMatch(segments.first)) {
      throw StorageException(
        type: StorageErrorType.unsafePath,
        message: 'Access to internal storage directories is forbidden.',
        path: relativePath,
      );
    }

    final normalizedRoot = p.normalize(p.absolute(rootDir));
    final resolved = p.normalize(p.joinAll([normalizedRoot, ...segments]));

    if (!p.isWithin(normalizedRoot, resolved)) {
      throw StorageException(
        type: StorageErrorType.unsafePath,
        message: 'Resolved path escapes the storage root directory.',
        path: relativePath,
      );
    }

    return resolved;
  }
}
