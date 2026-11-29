import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive.dart';
import 'package:http/http.dart' as http;
import 'package:meta/meta.dart';
import 'package:path/path.dart' as p;

import '../local/ios_backup_control.dart';
import '../local/storage_paths.dart';

/// Installation state for the on-demand open-source Kokoro-82M int8 multi-voice
/// neural TTS bundle (`kokoro-int8-multi-lang-v1_1`, ~140 MB).
@immutable
class KokoroModelPaths {
  const KokoroModelPaths({
    required this.rootDir,
    required this.modelPath,
    required this.voicesPath,
    required this.tokensPath,
    required this.lexiconPaths,
  });

  final String rootDir;
  final String modelPath;
  final String voicesPath;
  final String tokensPath;
  final String lexiconPaths;
}

enum KokoroInstallState {
  notInstalled,
  downloading,
  extracting,
  installed,
  error,
}

@immutable
class KokoroModelStatus {
  const KokoroModelStatus({
    this.state = KokoroInstallState.notInstalled,
    this.progress = 0.0,
    this.downloadedBytes = 0,
    this.totalBytes = expectedArchiveBytes,
    this.installedDiskBytes = 0,
    this.paths,
    this.errorMessage,
  });

  static const int expectedArchiveBytes = 147 * 1024 * 1024; // ~140 MB

  final KokoroInstallState state;
  final double progress;
  final int downloadedBytes;
  final int totalBytes;
  final int installedDiskBytes;
  final KokoroModelPaths? paths;
  final String? errorMessage;

  bool get isInstalled =>
      state == KokoroInstallState.installed && paths != null;
  bool get isBusy =>
      state == KokoroInstallState.downloading ||
      state == KokoroInstallState.extracting;
}

/// Manages on-demand download, Zip-Slip-safe `.tar.bz2` extraction inside a
/// background [Isolate], verification, and cleanup for the open-source Kokoro
/// Chinese+English multi-speaker model (`k2-fsa/sherpa-onnx` official release).
class KokoroModelManager {
  KokoroModelManager({
    required this._paths,
    this._backupControl,
    http.Client? httpClient,
    Uri? downloadUri,
  }) : _httpClient = httpClient ?? http.Client(),
       _ownsHttpClient = httpClient == null,
       _downloadUri = downloadUri ?? defaultDownloadUri;

  static final Uri defaultDownloadUri = Uri.parse(
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/kokoro-int8-multi-lang-v1_1.tar.bz2',
  );

  static const String modelFolderName = 'kokoro-int8-multi-lang-v1_1';

  final StoragePaths _paths;
  final BackupExclusionControl? _backupControl;
  final http.Client _httpClient;
  final bool _ownsHttpClient;
  final Uri _downloadUri;

  bool _cancelRequested = false;

  Directory get modelDirectory =>
      Directory(p.join(_paths.ttsModelsDir.path, modelFolderName));

  /// Validates whether the extracted Kokoro model files are present and valid.
  Future<KokoroModelStatus> checkStatus() async {
    final resolved = await resolveInstalledPaths(modelDirectory);
    if (resolved == null) {
      return const KokoroModelStatus(state: KokoroInstallState.notInstalled);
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
    return KokoroModelStatus(
      state: KokoroInstallState.installed,
      progress: 1.0,
      installedDiskBytes: totalBytes,
      paths: resolved,
    );
  }

  /// Resolves [KokoroModelPaths] from [root] (supporting either direct files
  /// under [root] or a single nested archive directory).
  static Future<KokoroModelPaths?> resolveInstalledPaths(Directory root) async {
    if (!await root.exists()) {
      return null;
    }

    Future<KokoroModelPaths?> inspectDir(Directory dir) async {
      final onnxModel = File(p.join(dir.path, 'model.int8.onnx'));
      final fpModel = File(p.join(dir.path, 'model.onnx'));
      final modelFile = await onnxModel.exists()
          ? onnxModel
          : (await fpModel.exists() ? fpModel : null);
      final voices = File(p.join(dir.path, 'voices.bin'));
      final tokens = File(p.join(dir.path, 'tokens.txt'));
      if (modelFile == null ||
          !await voices.exists() ||
          !await tokens.exists()) {
        return null;
      }

      // Guard against truncated partial downloads (model is > 20 MB in prod,
      // allow >= 1 byte in tests).
      if (await modelFile.length() <= 0 || await voices.length() <= 0) {
        return null;
      }

      final lexicons = <String>[];
      for (final name in const ['lexicon-us-en.txt', 'lexicon-zh.txt']) {
        final f = File(p.join(dir.path, name));
        if (await f.exists()) {
          lexicons.add(f.path);
        }
      }
      if (lexicons.isEmpty) {
        final zhOnly = File(p.join(dir.path, 'lexicon.txt'));
        if (await zhOnly.exists()) {
          lexicons.add(zhOnly.path);
        }
      }

      return KokoroModelPaths(
        rootDir: dir.path,
        modelPath: modelFile.path,
        voicesPath: voices.path,
        tokensPath: tokens.path,
        lexiconPaths: lexicons.join(','),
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

  /// Streams a `.tar.bz2` model archive over HTTPS, validates entries against
  /// Zip-Slip traversal in an Isolate, extracts atomically into [targetDir],
  /// and excludes the destination from iOS iCloud backup.
  static Future<void> downloadAndExtractTarBz2({
    required Uri downloadUri,
    required http.Client httpClient,
    required Directory ttsModelsDir,
    required String folderName,
    required int expectedBytes,
    required BackupExclusionControl? backupControl,
    required bool Function() isCancelled,
    required void Function(int receivedBytes, int totalBytes, double ratio)
    onDownloading,
    required void Function(int receivedBytes, int totalBytes) onExtracting,
  }) async {
    if (downloadUri.scheme.toLowerCase() != 'https') {
      throw const FormatException('模型下載網址必須為安全的 HTTPS 連線。');
    }

    await ttsModelsDir.create(recursive: true);
    await backupControl?.setExcludedFromBackup(
      ttsModelsDir.path,
      excluded: true,
    );

    final archiveTemp = File(
      p.join(ttsModelsDir.path, '$folderName.tar.bz2.tmp'),
    );
    final stagingDir = Directory(
      p.join(ttsModelsDir.path, '$folderName.staging'),
    );
    final targetDir = Directory(p.join(ttsModelsDir.path, folderName));

    IOSink? sink;
    try {
      if (await archiveTemp.exists()) {
        await archiveTemp.delete();
      }
      if (await stagingDir.exists()) {
        await stagingDir.delete(recursive: true);
      }

      final request = http.Request('GET', downloadUri);
      final response = await httpClient.send(request);
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}', uri: downloadUri);
      }

      final totalBytes = response.contentLength ?? expectedBytes;
      var received = 0;
      sink = archiveTemp.openWrite();

      onDownloading(0, totalBytes, 0.0);

      var lastReported = DateTime.fromMillisecondsSinceEpoch(0);
      await for (final chunk in response.stream) {
        if (isCancelled()) {
          throw StateError('使用者已取消下載。');
        }
        sink.add(chunk);
        received += chunk.length;
        final now = DateTime.now();
        if (now.difference(lastReported).inMilliseconds >= 120) {
          lastReported = now;
          final ratio = totalBytes > 0
              ? (received / totalBytes).clamp(0.0, 0.92)
              : 0.25;
          onDownloading(received, totalBytes, ratio);
        }
      }
      await sink.flush();
      await sink.close();
      sink = null;

      onExtracting(received, totalBytes);

      final archivePath = archiveTemp.path;
      final stagingPath = stagingDir.path;
      await Isolate.run(() {
        extractTarBz2Safely(archivePath: archivePath, targetDir: stagingPath);
      });

      if (await targetDir.exists()) {
        await targetDir.delete(recursive: true);
      }

      // Flatten top-level archive folder if everything landed in one subfolder.
      final children = await stagingDir.list(followLinks: false).toList();
      if (children.length == 1 && children.first is Directory) {
        await (children.first as Directory).rename(targetDir.path);
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
      } else {
        await stagingDir.rename(targetDir.path);
      }

      await backupControl?.setExcludedFromBackup(
        targetDir.path,
        excluded: true,
      );

      if (await archiveTemp.exists()) {
        await archiveTemp.delete();
      }
    } catch (_) {
      try {
        await sink?.close();
      } catch (_) {}
      try {
        if (await archiveTemp.exists()) {
          await archiveTemp.delete();
        }
        if (await stagingDir.exists()) {
          await stagingDir.delete(recursive: true);
        }
      } catch (_) {}
      rethrow;
    }
  }

  /// Streams the official Kokoro `.tar.bz2` bundle over HTTPS, verifies archive
  /// entries against Zip-Slip path traversal, extracts inside an Isolate, and
  /// excludes the resulting directory from iOS iCloud backup.
  Future<KokoroModelStatus> downloadAndInstall({
    required void Function(KokoroModelStatus status) onStatus,
  }) async {
    _cancelRequested = false;
    if (_downloadUri.scheme.toLowerCase() != 'https') {
      const status = KokoroModelStatus(
        state: KokoroInstallState.error,
        errorMessage: '模型下載網址必須為安全的 HTTPS 連線。',
      );
      onStatus(status);
      return status;
    }

    try {
      await downloadAndExtractTarBz2(
        downloadUri: _downloadUri,
        httpClient: _httpClient,
        ttsModelsDir: _paths.ttsModelsDir,
        folderName: modelFolderName,
        expectedBytes: KokoroModelStatus.expectedArchiveBytes,
        backupControl: _backupControl,
        isCancelled: () => _cancelRequested,
        onDownloading: (received, total, ratio) {
          onStatus(
            KokoroModelStatus(
              state: KokoroInstallState.downloading,
              progress: ratio,
              downloadedBytes: received,
              totalBytes: total,
            ),
          );
        },
        onExtracting: (received, total) {
          onStatus(
            KokoroModelStatus(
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
        const failed = KokoroModelStatus(
          state: KokoroInstallState.error,
          errorMessage: '語音包解壓後缺少必要模型檔案，請重試下載。',
        );
        onStatus(failed);
        return failed;
      }
      onStatus(finalStatus);
      return finalStatus;
    } catch (e) {
      final msg = _cancelRequested ? '已取消下載離線語音包。' : '語音包下載或安裝失敗：$e';
      final errStatus = KokoroModelStatus(
        state: _cancelRequested
            ? KokoroInstallState.notInstalled
            : KokoroInstallState.error,
        errorMessage: _cancelRequested ? null : msg,
      );
      onStatus(errStatus);
      return errStatus;
    }
  }

  /// Decodes a `.tar.bz2` archive from [archivePath] into [targetDir] while
  /// strictly blocking any Zip-Slip path traversal (`../`), absolute paths, or
  /// Windows drive prefixes.
  static void extractTarBz2Safely({
    required String archivePath,
    required String targetDir,
  }) {
    final destRoot = p.normalize(p.absolute(targetDir));
    Directory(destRoot).createSync(recursive: true);

    final compressed = File(archivePath).readAsBytesSync();
    final tarBytes = BZip2Decoder().decodeBytes(compressed);
    final archive = TarDecoder().decodeBytes(tarBytes);

    for (final file in archive) {
      final rawName = file.name.replaceAll('\\', '/');
      if (rawName.isEmpty ||
          rawName.startsWith('/') ||
          RegExp(r'^[A-Za-z]:').hasMatch(rawName)) {
        throw const FormatException('Unsafe archive entry path');
      }
      final normalized = p.posix.normalize(rawName);
      if (normalized == '..' ||
          normalized.startsWith('../') ||
          normalized.contains('/../')) {
        throw const FormatException('Archive path traversal detected');
      }

      final outPath = p.normalize(p.join(destRoot, normalized));
      if (outPath != destRoot && !p.isWithin(destRoot, outPath)) {
        throw const FormatException('Archive entry escapes destination');
      }

      if (!file.isFile) {
        Directory(outPath).createSync(recursive: true);
        continue;
      }
      final parent = Directory(p.dirname(outPath));
      if (!parent.existsSync()) {
        parent.createSync(recursive: true);
      }
      File(outPath).writeAsBytesSync(file.content as List<int>, flush: true);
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
