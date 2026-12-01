import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shutianxia/data/audio/bundled_g2pw_model_manager.dart';
import 'package:shutianxia/data/local/ios_backup_control.dart';
import 'package:shutianxia/data/local/storage_paths.dart';

class _FakeAssetBundle extends CachingAssetBundle {
  _FakeAssetBundle(this.files);

  final Map<String, List<int>> files;

  @override
  Future<ByteData> load(String key) async {
    final bytes = files[key];
    if (bytes == null) {
      throw StateError('Missing asset: $key');
    }
    return ByteData.sublistView(Uint8List.fromList(bytes));
  }
}

class _RecordingBackupControl implements BackupExclusionControl {
  final List<String> excludedPaths = [];

  @override
  Future<void> setExcludedFromBackup(
    String path, {
    bool excluded = true,
  }) async {
    if (excluded) {
      excludedPaths.add(path);
    }
  }
}

void main() {
  group('BundledG2pWModelManager', () {
    late Directory tempRoot;
    late StoragePaths paths;
    late _RecordingBackupControl backupControl;

    setUp(() async {
      tempRoot = await Directory.systemTemp.createTemp('shutianxia_g2pw_test_');
      paths = StoragePaths.forTesting(tempRoot);
      backupControl = _RecordingBackupControl();
    });

    tearDown(() async {
      if (await tempRoot.exists()) {
        await tempRoot.delete(recursive: true);
      }
    });

    test('materializes bundled g2pW assets once and marks iCloud backup exclusion', () async {
      final bundle = _FakeAssetBundle({
        '${BundledG2pWModelManager.assetPrefix}/${BundledG2pWModelManager.modelFileName}':
            [1, 2, 3, 4],
        '${BundledG2pWModelManager.assetPrefix}/${BundledG2pWModelManager.vocabFileName}':
            utf8.encode('[PAD]\n[CLS]\n'),
        '${BundledG2pWModelManager.assetPrefix}/${BundledG2pWModelManager.polyphonicCharsFileName}':
            utf8.encode('行\thang2\n行\txing2\n'),
        '${BundledG2pWModelManager.assetPrefix}/${BundledG2pWModelManager.bopomofoMapFileName}':
            utf8.encode('{"ㄏㄤ":"hang"}'),
      });

      final manager = BundledG2pWModelManager(
        paths: paths,
        backupControl: backupControl,
        assetBundle: bundle,
      );

      expect(await manager.isAvailable(), isTrue);
      final resolved = await manager.ensureMaterialized();
      expect(resolved, isNotNull);
      expect(File(resolved!.modelPath).existsSync(), isTrue);
      expect(File(resolved.vocabPath).existsSync(), isTrue);
      expect(File(resolved.polyphonicCharsPath).existsSync(), isTrue);
      expect(resolved.bopomofoToPinyinPath, isNotNull);
      expect(resolved.s2tDictPath, isNull);
      expect(backupControl.excludedPaths, contains(paths.ttsModelsDir.path));
      expect(backupControl.excludedPaths, contains(manager.modelDirectory.path));
    });

    test('returns null cleanly when bundled g2pW assets are absent', () async {
      final manager = BundledG2pWModelManager(
        paths: paths,
        backupControl: backupControl,
        assetBundle: _FakeAssetBundle(const {}),
      );

      expect(await manager.isAvailable(), isFalse);
      expect(await manager.ensureMaterialized(), isNull);
    });
  });
}
