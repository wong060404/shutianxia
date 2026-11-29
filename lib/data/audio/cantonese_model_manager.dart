import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../local/ios_backup_control.dart';
import '../local/storage_paths.dart';
import 'kokoro_model_manager.dart';

/// File layout for the offline open-source Cantonese VITS neural TTS bundle
/// (`vits-cantonese-hf-xiaomaiiwn`, ~103 MB).
@immutable
class CantoneseModelPaths {
  const CantoneseModelPaths({
    required this.rootDir,
    required this.modelPath,
    required this.lexiconPath,
    required this.tokensPath,
    this.ruleFstsPath = '',
  });

  final String rootDir;
  final String modelPath;
  final String lexiconPath;
  final String tokensPath;
  final String ruleFstsPath;
}

@immutable
class CantoneseModelStatus {
  const CantoneseModelStatus({
    this.state = KokoroInstallState.notInstalled,
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = expectedArchiveBytes,
    this.installedDiskBytes = 0,
    this.paths,
    this.errorMessage,
  });

  static const int expectedArchiveBytes = 108 * 1024 * 1024; // ~103 MB

  final KokoroInstallState state;
  final double progress;
  final int downloadedBytes;
  final int totalBytes;
  final int installedDiskBytes;
  final CantoneseModelPaths? paths;
  final String? errorMessage;

  bool get isInstalled =>
      state == KokoroInstallState.installed && paths != null;
  bool get isBusy =>
      state == KokoroInstallState.downloading ||
      state == KokoroInstallState.extracting;
}

/// Manages on-demand HTTPS download, Zip-Slip-safe `.tar.bz2` extraction inside
/// a background Isolate, validation, and cleanup for the open-source Cantonese
/// VITS neural speech model (`k2-fsa/sherpa-onnx` official release).
class CantoneseModelManager {
  CantoneseModelManager({
    required this._paths,
    this._backupControl,
    http.Client? httpClient,
    Uri? downloadUri,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _downloadUri = downloadUri ?? defaultDownloadUri;

  static final Uri defaultDownloadUri = Uri.parse(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/vits-cantonese-hf-xiaomaiiwn.tar.bz2',
  );

  static const String modelFolderName = 'vits-cantonese-hf-xiaomaiiwn';

  final StoragePaths _paths;
  final BackupExclusionControl? _backupControl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Uri _downloadUri;

  bool _cancelRequested = false;

  Directory get modelDirectory =>
      Directory(p.join(_paths.ttsModelsDir.path, modelFolderName));

  /// Validates whether extracted Cantonese neural VITS files are present.
  Future<CantoneseModelStatus> checkStatus() async {
    final resolved = await resolveInstalledPaths(modelDirectory);
    if (resolved == null) {
      return const CantoneseModelStatus(state: KokoroInstallState.notInstalled);
    }
    var totalBytes = 0;
    await for (final entity in Directory(
      resolved.rootDir,
    ).list(recursive: true, followLinks: false)) {
      if (entity is File) {
        try {
          totalBytes += await entity.length();
        } catch (_) {}
      }
    }
    return CantoneseModelStatus(
      state: KokoroInstallState.installed,
      progress: 1.0,
      installedDiskBytes: totalBytes,
      paths: resolved,
    );
  }

  /// Resolves [CantoneseModelPaths] from [root] (supporting either direct files
  /// or a single nested archive subfolder).
  static Future<CantoneseModelPaths?> resolveInstalledPaths(
    Directory root,
  ) async {
    if (!await root.exists()) {
      return null;
    }

    Future<CantoneseModelPaths?> inspectDir(Directory dir) async {
      final preferred = File(
        p.join(dir.path, 'vits-cantonese-hf-xiaomaiiwn.onnx'),
      );
      File? modelFile;
      if (await preferred.exists()) {
        modelFile = preferred;
      } else {
        await for (final entity in dir.list(followLinks: false)) {
          if (entity is File && entity.path.toLowerCase().endsWith('.onnx')) {
            modelFile = entity;
            break;
          }
        }
      }
      final tokens = File(p.join(dir.path, 'tokens.txt'));
      final lexicon = File(p.join(dir.path, 'lexicon.txt'));
      if (modelFile == null ||
          !await tokens.exists() ||
          !await lexicon.exists()) {
        return null;
      }
      if (await modelFile.length() <= 0 || await tokens.length() <= 0) {
        return null;
      }
      final ruleFst = File(p.join(dir.path, 'rule.fst'));
      return CantoneseModelPaths(
        rootDir: dir.path,
        modelPath: modelFile.path,
        lexiconPath: lexicon.path,
        tokensPath: tokens.path,
        ruleFstsPath: await ruleFst.exists() ? ruleFst.path : '',
      );
    }

    final direct = await inspectDir(root);
    if (direct != null) {
      return direct;
    }
    await for (final entity in root.list(followLinks: false)) {
      if (entity is Directory) {
        final nested = await inspectDir(entity);
        if (nested != null) {
          return nested;
        }
      }
    }
    return null;
  }

  void cancelDownload() {
    _cancelRequested = true;
  }

  /// Downloads and installs the offline Cantonese VITS neural TTS bundle.
  Future<CantoneseModelStatus> downloadAndInstall({
    required void Function(CantoneseModelStatus status) onStatus,
  }) async {
    _cancelRequested = false;
    if (_downloadUri.scheme.toLowerCase() != 'https') {
      const status = CantoneseModelStatus(
        state: KokoroInstallState.error,
        errorMessage: '模型下載網址必須為安全的 HTTPS 連線。',
      );
      onStatus(status);
      return status;
    }

    try {
      await KokoroModelManager.downloadAndExtractTarBz2(
        downloadUri: _downloadUri,
        httpClient: _httpClient,
        ttsModelsDir: _paths.ttsModelsDir,
        folderName: modelFolderName,
        expectedBytes: CantoneseModelStatus.expectedArchiveBytes,
        backupControl: _backupControl,
        isCancelled: () => _cancelRequested,
        onDownloading: (received, total, ratio) {
          onStatus(
            CantoneseModelStatus(
              state: KokoroInstallState.downloading,
              progress: ratio,
              downloadedBytes: received,
              totalBytes: total,
            ),
          );
        },
        onExtracting: (received, total) {
          onStatus(
            CantoneseModelStatus(
              state: KokoroInstallState.extracting,
              progress: 0.94,
              downloadedBytes: received,
              totalBytes: total,
            ),
          );
        },
      );

      final finalStatus = await checkStatus();
      if (!finalStatus.isInstalled) {
        const failed = CantoneseModelStatus(
          state: KokoroInstallState.error,
          errorMessage: '廣東話語音包解壓後缺少必要模型檔案，請重試下載。',
        );
        onStatus(failed);
        return failed;
      }
      onStatus(finalStatus);
      return finalStatus;
    } catch (e) {
      final msg = _cancelRequested ? '已取消下載離線廣東話語音包。' : '廣東話語音包下載或安裝失敗：$e';
      final errStatus = CantoneseModelStatus(
        state: _cancelRequested
            ? KokoroInstallState.notInstalled
            : KokoroInstallState.error,
        errorMessage: _cancelRequested ? null : msg,
      );
      onStatus(errStatus);
      return errStatus;
    }
  }

  Future<void> deleteModel() async {
    if (await modelDirectory.exists()) {
      await modelDirectory.delete(recursive: true);
    }
  }

  void dispose() {
    if (_ownsHttpClient) {
      _httpClient.close();
    }
  }
}
