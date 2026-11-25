import 'dart:io';

import 'package:flutter/services.dart';

/// Abstraction controlling platform backup exclusion flags (iOS
/// `NSURLIsExcludedFromBackupKey`).
abstract interface class BackupExclusionControl {
  Future<void> setExcludedFromBackup(String path, {bool excluded = true});
}

/// Production implementation calling the lightweight Swift MethodChannel
/// registered in `ios/Runner/AppDelegate.swift`.
///
/// Safely acts as a no-op on non-iOS platforms.
class PlatformBackupExclusionControl implements BackupExclusionControl {
  const PlatformBackupExclusionControl();

  static const MethodChannel _channel = MethodChannel(
    'app.shutianxia/ios_backup',
  );

  @override
  Future<void> setExcludedFromBackup(
    String path, {
    bool excluded = true,
  }) async {
    if (!Platform.isIOS) {
      return;
    }
    try {
      await _channel.invokeMethod<bool>('setExcludedFromBackup', {
        'path': path,
        'excluded': excluded,
      });
    } on MissingPluginException {
      // Safe no-op in headless/test environments without native host channel.
    }
  }
}

/// No-op implementation for unit tests or desktop environments.
class NoOpBackupExclusionControl implements BackupExclusionControl {
  const NoOpBackupExclusionControl();

  @override
  Future<void> setExcludedFromBackup(
    String path, {
    bool excluded = true,
  }) async {}
}
