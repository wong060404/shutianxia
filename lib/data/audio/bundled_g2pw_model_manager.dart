import 'dart:io';

import 'package:flutter/services.dart';
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../local/ios_backup_control.dart';
import '../local/storage_paths.dart';

/// Resolved filesystem paths for the app-bundled `g2pW` INT8 Mandarin
/// polyphone disambiguation ONNX model (`assets/tts/g2pw_int8/`).
@immutable
class BundledG2pWModelPaths {
  const BundledG2pWModelPaths({
    required this.rootDir,
    required this.modelPath,
    required this.vocabPath,
    required this.polyphonicCharsPath,
    this.bopomofoToPinyinPath,
    this.s2tDictPath,
  });

  final String rootDir;
  final String modelPath;
  final String vocabPath;
  final String polyphonicCharsPath;

  /// Optional JSON mapping Bopomofo (without tone) to Hanyu Pinyin base.
  final String? bopomofoToPinyinPath;

  /// Optional Simplified -> Traditional single-char mapping for Traditional-
  /// trained g2pW checkpoints (`bert-base-chinese_s2t_dict.txt`).
  final String? s2tDictPath;
}

/// Materializes the bundled `g2pW` INT8 ONNX model and tokenizer/label assets
/// from Flutter assets into `Application Support/shutianxia/tts_models/` once
/// so `dart:ffi` ONNX Runtime inside the Kokoro worker Isolate can open direct
/// filesystem paths while keeping iCloud backups clean.
class BundledG2pWModelManager {
  BundledG2pWModelManager({
    required this._paths,
    this._backupControl,
    AssetBundle? assetBundle,
  }) : _assetBundle = assetBundle ?? rootBundle;

  static const String assetPrefix = 'assets/tts/g2pw_int8';
  static const String modelFolderName = 'bundled-g2pw-int8';
  static const String modelFileName = 'g2pW.int8.onnx';
  static const String vocabFileName = 'vocab.txt';
  static const String polyphonicCharsFileName = 'POLYPHONIC_CHARS.txt';
  static const String bopomofoMapFileName =
      'bopomofo_to_pinyin_wo_tune_dict.json';
  static const String s2tDictFileName = 'bert-base-chinese_s2t_dict.txt';

  static const List<String> requiredFiles = <String>[
    modelFileName,
    vocabFileName,
    polyphonicCharsFileName,
  ];

  static const List<String> optionalFiles = <String>[
    bopomofoMapFileName,
    s2tDictFileName,
  ];

  final StoragePaths _paths;
  final BackupExclusionControl? _backupControl;
  final AssetBundle _assetBundle;

  Future<BundledG2pWModelPaths?>? _inflight;

  Directory get modelDirectory =>
      Directory(p.join(_paths.ttsModelsDir.path, modelFolderName));

  /// Returns cached paths if already extracted to disk, otherwise copies the
  /// bundled asset files once into [modelDirectory] and marks them excluded
  /// from iCloud backup. Returns `null` if the bundled model assets are absent
  /// (allowing graceful fallback to rule-based polyphone disambiguation).
  Future<BundledG2pWModelPaths?> ensureMaterialized() {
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

  /// Fast check for whether the bundled g2pW INT8 model is present on disk or
  /// packaged in the Flutter asset bundle.
  Future<bool> isAvailable() async {
    final onDisk = await resolveExistingPaths(modelDirectory);
    if (onDisk != null) {
      return true;
    }
    try {
      final probe = await _assetBundle.load('$assetPrefix/$vocabFileName');
      return probe.lengthInBytes > 0;
    } catch (_) {
      return false;
    }
  }

  static Future<BundledG2pWModelPaths?> resolveExistingPaths(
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
    final bopomofoFile = File(p.join(dir.path, bopomofoMapFileName));
    final s2tFile = File(p.join(dir.path, s2tDictFileName));
    return BundledG2pWModelPaths(
      rootDir: dir.path,
      modelPath: p.join(dir.path, modelFileName),
      vocabPath: p.join(dir.path, vocabFileName),
      polyphonicCharsPath: p.join(dir.path, polyphonicCharsFileName),
      bopomofoToPinyinPath:
          await bopomofoFile.exists() && await bopomofoFile.length() > 0
              ? bopomofoFile.path
              : null,
      s2tDictPath: await s2tFile.exists() && await s2tFile.length() > 0
          ? s2tFile.path
          : null,
    );
  }

  Future<BundledG2pWModelPaths?> _materializeInternal() async {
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
        final ok = await _copyAssetIfNeeded(name);
        if (!ok) {
          return null;
        }
      }
      for (final name in optionalFiles) {
        await _copyAssetIfNeeded(name);
      }

      return await resolveExistingPaths(modelDirectory);
    } catch (_) {
      return null;
    }
  }

  Future<bool> _copyAssetIfNeeded(String name) async {
    final target = File(p.join(modelDirectory.path, name));
    if (await target.exists() && await target.length() > 0) {
      return true;
    }
    try {
      final data = await _assetBundle.load('$assetPrefix/$name');
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      if (bytes.isEmpty) {
        return false;
      }
      final tmp = File('${target.path}.tmp');
      await tmp.writeAsBytes(bytes, flush: true);
      if (await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
      return true;
    } catch (_) {
      return false;
    }
  }
}
