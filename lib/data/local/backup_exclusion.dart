import 'dart:io';

import 'package:flutter/services.dart';

/// Platform hook to exclude financial storage directories/files from cloud backup.
abstract interface class BackupExclusionService {
  Future<void> excludeFromBackup(String path);
}

/// Platform-backed [BackupExclusionService].
///
/// - On Android, cloud backup is disabled at the manifest level
///   (`android:allowBackup="false"` and `android:fullBackupContent="false"`).
/// - On iOS, invokes the native `NSURLIsExcludedFromBackupKey` method channel.
class PlatformBackupExclusionService implements BackupExclusionService {
  const PlatformBackupExclusionService();

  static const MethodChannel _channel = MethodChannel(
    'com.myexpensebook.app/storage_backup',
  );

  @override
  Future<void> excludeFromBackup(String path) async {
    if (!Platform.isIOS) return;
    try {
      await _channel.invokeMethod<void>('excludeFromBackup', {'path': path});
    } on MissingPluginException {
      // No-op in headless unit tests where the iOS host channel is absent.
    }
  }
}
