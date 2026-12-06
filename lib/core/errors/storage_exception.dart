import 'dart:io';

/// Categorized error types for local JSON storage operations.
enum StorageErrorType {
  fileNotFound,
  invalidJson,
  permissionDenied,
  diskFull,
  unsafePath,
  schemaMismatch,
  migrationFailed,
  corruptedData,
  ioError,
}

/// Domain-agnostic storage exception with clear failure classification.
class StorageException implements Exception {
  const StorageException({
    required this.type,
    required this.message,
    this.path,
    this.cause,
    this.stackTrace,
  });

  final StorageErrorType type;
  final String message;
  final String? path;
  final Object? cause;
  final StackTrace? stackTrace;

  @override
  String toString() {
    final pathInfo = path != null ? ' (path: $path)' : '';
    return 'StorageException(${type.name}): $message$pathInfo';
  }
}

/// Classifies a [FileSystemException] into a [StorageException].
StorageException classifyFileSystemException(
  FileSystemException error, {
  String? path,
  StackTrace? stackTrace,
}) {
  final osError = error.osError;
  final code = osError?.errorCode;
  final lowerMsg = '${error.message} ${osError?.message ?? ''}'.toLowerCase();

  // POSIX error codes across macOS/iOS/Linux:
  // ENOENT = 2
  // EPERM = 1, EACCES = 13
  // ENOSPC = 28, EDQUOT = 69 (macOS/BSD) or 122 (Linux)
  if (code == 2 || lowerMsg.contains('no such file')) {
    return StorageException(
      type: StorageErrorType.fileNotFound,
      message: error.message,
      path: path ?? error.path,
      cause: error,
      stackTrace: stackTrace,
    );
  }
  if (code == 1 ||
      code == 13 ||
      lowerMsg.contains('permission denied') ||
      lowerMsg.contains('operation not permitted')) {
    return StorageException(
      type: StorageErrorType.permissionDenied,
      message: error.message,
      path: path ?? error.path,
      cause: error,
      stackTrace: stackTrace,
    );
  }
  if (code == 28 ||
      code == 69 ||
      code == 122 ||
      lowerMsg.contains('no space left') ||
      lowerMsg.contains('disk full') ||
      lowerMsg.contains('quota exceeded')) {
    return StorageException(
      type: StorageErrorType.diskFull,
      message: error.message,
      path: path ?? error.path,
      cause: error,
      stackTrace: stackTrace,
    );
  }

  return StorageException(
    type: StorageErrorType.ioError,
    message: error.message,
    path: path ?? error.path,
    cause: error,
    stackTrace: stackTrace,
  );
}
