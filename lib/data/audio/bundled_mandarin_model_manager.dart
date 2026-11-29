import 'dart:io';

import 'package:flutter/services.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../local/ios_backup_control.dart';
import '../local/storage_paths.dart';

/// Resolved filesystem paths for the app-bundled CC0 Mandarin Putonghua
/// neural VITS model (`vits-piper-zh_CN-chaowen-medium-int8`, ~20 MB).
///
/// Running Mandarin through this bundled on-device `sherpa_onnx` model makes
/// Putonghua speech 100% independent of iOS system language settings (bypassing
/// iOS 18/26 `AVSpeechSynthesizer` bugs where `zh-HK` devices speak `zh-CN` as
/// Cantonese).
@immutable
class BundledMandarinModelPaths {
  const BundledMandarinModelPaths({
    required this.rootDir,
    required this.modelPath,
    required this.lexiconPath,
    required this.tokensPath,
    required this.ruleFstsPath,
  });

  final String rootDir;
  final String modelPath;
  final String lexiconPath;
  final String tokensPath;
  final String ruleFstsPath;
}

/// Materializes the bundled CC0 Mandarin neural TTS model from Flutter app
/// assets into `Application Support/shutianxia/tts_models/` once so C++
/// `sherpa_onnx` can open direct filesystem paths inside a worker Isolate.
class BundledMandarinModelManager {
  BundledMandarinModelManager({
    required this._paths,
    this._backupControl,
    AssetBundle? assetBundle,
  }) : _assetBundle = assetBundle ?? rootBundle;

  static const String assetPrefix = 'assets/tts/mandarin_chaowen';
  static const String modelFolderName = 'bundled-zh-cn-chaowen-int8';
  static const String modelFileName = 'zh_CN-chaowen-medium.onnx';
  static const List<String> requiredFiles = <String>[
    modelFileName,
    'lexicon.txt',
    'tokens.txt',
    'phone.fst',
    'date.fst',
    'number.fst',
  ];

  final StoragePaths _paths;
  final BackupExclusionControl? _backupControl;
  final AssetBundle _assetBundle;

  Future<BundledMandarinModelPaths?>? _inflight;

  Directory get modelDirectory =>
      Directory(p.join(_paths.ttsModelsDir.path, modelFolderName));

  /// Returns cached paths if already extracted to disk, otherwise copies the
  /// bundled asset files once into [modelDirectory] and marks them excluded
  /// from iCloud backup.
  Future<BundledMandarinModelPaths?> ensureMaterialized() {
    final existing = _inflight;
    if (existing != null) {
      return existing;
    }
    final future = _materializeInternal();
    _inflight = future;
    future.whenComplete(() {
      if (identical(_inflight, future)) {
        _inflight = null;
      }
    });
    return future;
  }

  /// Fast check for whether the bundled Mandarin model is already materialized
  /// on disk or present in the Flutter asset bundle.
  Future<bool> isAvailable() async {
    final onDisk = await resolveExistingPaths(modelDirectory);
    if (onDisk != null) {
      return true;
    }
    try {
      final probe = await _assetBundle.load('$assetPrefix/tokens.txt');
      return probe.lengthInBytes > 0;
    } catch (_) {
      return false;
    }
  }

  static Future<BundledMandarinModelPaths?> resolveExistingPaths(
    Directory dir,
  ) async {
    if (!await dir.exists()) {
      return null;
    }
    for (final name in requiredFiles) {
      final file = File(p.join(dir.path, name));
      if (!await file.exists() || await file.length() <= 0) {
        return null;
      }
    }
    return BundledMandarinModelPaths(
      rootDir: dir.path,
      modelPath: p.join(dir.path, modelFileName),
      lexiconPath: p.join(dir.path, 'lexicon.txt'),
      tokensPath: p.join(dir.path, 'tokens.txt'),
      ruleFstsPath: [
        p.join(dir.path, 'phone.fst'),
        p.join(dir.path, 'date.fst'),
        p.join(dir.path, 'number.fst'),
      ].join(','),
    );
  }

  Future<BundledMandarinModelPaths?> _materializeInternal() async {
    final cached = await resolveExistingPaths(modelDirectory);
    if (cached != null) {
      return cached;
    }

    try {
      await _paths.ttsModelsDir.create(recursive: true);
      await _backupControl?.setExcludedFromBackup(
        _paths.ttsModelsDir.path,
        excluded: true,
      );
      await modelDirectory.create(recursive: true);
      await _backupControl?.setExcludedFromBackup(
        modelDirectory.path,
        excluded: true,
      );

      for (final name in requiredFiles) {
        final target = File(p.join(modelDirectory.path, name));
        if (await target.exists() && await target.length() > 0) {
          continue;
        }
        final data = await _assetBundle.load('$assetPrefix/$name');
        final bytes = data.buffer.asUint8List(
          data.offsetInBytes,
          data.lengthInBytes,
        );
        final tmp = File('${target.path}.tmp');
        await tmp.writeAsBytes(bytes, flush: true);
        if (await target.exists()) {
          await target.delete();
        }
        await tmp.rename(target.path);
      }

      return await resolveExistingPaths(modelDirectory);
    } catch (_) {
      return null;
    }
  }
}
