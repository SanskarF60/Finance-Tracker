import 'dart:io';

/// Abstraction over `dart:io` file system operations for testability.
abstract interface class FileIoAdapter {
  Future<void> ensureDirectory(String path);
  Future<bool> fileExists(String path);
  Future<String> readAsString(String path);
  Future<void> writeStringAndFlush(String path, String contents);
  Future<void> renameFile(String sourcePath, String destinationPath);
  Future<void> deleteFile(String path);
  Future<List<String>> listFileNames(String directoryPath);
}

/// Production [FileIoAdapter] backed by `dart:io`.
class LocalFileIoAdapter implements FileIoAdapter {
  const LocalFileIoAdapter();

  @override
  Future<void> ensureDirectory(String path) async {
    final dir = Directory(path);
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
  }

  @override
  Future<bool> fileExists(String path) => File(path).exists();

  @override
  Future<String> readAsString(String path) => File(path).readAsString();

  @override
  Future<void> writeStringAndFlush(String path, String contents) async {
    final file = File(path);
    await ensureDirectory(file.parent.path);
    final raf = await file.open(mode: FileMode.writeOnly);
    try {
      await raf.writeString(contents);
      await raf.flush();
    } finally {
      await raf.close();
    }
  }

  @override
  Future<void> renameFile(String sourcePath, String destinationPath) async {
    final destination = File(destinationPath);
    await ensureDirectory(destination.parent.path);
    await File(sourcePath).rename(destinationPath);
  }

  @override
  Future<void> deleteFile(String path) async {
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<List<String>> listFileNames(String directoryPath) async {
    final dir = Directory(directoryPath);
    if (!await dir.exists()) return const [];
    final names = <String>[];
    await for (final entity in dir.list()) {
      if (entity is File) {
        names.add(entity.uri.pathSegments.last);
      }
    }
    return names;
  }
}
