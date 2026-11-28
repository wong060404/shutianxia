import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../domain/models/app_settings.dart';
import 'storage_paths.dart';

/// Persists user-imported `.ttf` / `.otf` / `.ttc` reading font files locally
/// inside `documentsRoot/custom_fonts/` alongside a JSON manifest.
class CustomFontStore {
  CustomFontStore({required this.paths});

  static const int maxFontFileBytes = 40 * 1024 * 1024; // 40 MB
  static const Set<String> allowedExtensions = {'.ttf', '.otf', '.ttc'};

  final StoragePaths paths;
  static const Uuid _uuid = Uuid();

  Future<List<CustomReaderFont>> listFonts() async {
    final file = paths.customFontsManifestFile;
    if (!await file.exists()) {
      return const [];
    }
    try {
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        return const [];
      }
      final result = <CustomReaderFont>[];
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = CustomReaderFont.fromJson(item);
          if (parsed != null) {
            final fontFile = _fontFile(parsed.fileName);
            if (await fontFile.exists()) {
              result.add(parsed);
            }
          }
        }
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  Future<Uint8List?> readFontBytes(CustomReaderFont font) async {
    final file = _fontFile(font.fileName);
    if (!await file.exists()) {
      return null;
    }
    try {
      return await file.readAsBytes();
    } catch (_) {
      return null;
    }
  }

  /// Validates and persists raw font bytes, returning the created metadata.
  Future<CustomReaderFont> saveFont({
    required String originalFileName,
    required Uint8List bytes,
  }) async {
    final trimmedName = p.basename(originalFileName.trim());
    final ext = p.extension(trimmedName).toLowerCase();
    if (!allowedExtensions.contains(ext)) {
      throw const FormatException('僅支援匯入 .ttf、.otf 或 .ttc 字體檔案。');
    }
    if (bytes.isEmpty) {
      throw const FormatException('字體檔案內容為空。');
    }
    if (bytes.length > maxFontFileBytes) {
      throw const FormatException('字體檔案過大（上限 40 MB）。');
    }

    await paths.customFontsDir.create(recursive: true);

    final id = _uuid.v4().replaceAll('-', '').substring(0, 12);
    final storedFileName = 'font_$id$ext';
    final displayName = _deriveDisplayName(trimmedName);
    final familyName = 'stx_custom_$id';

    final target = _fontFile(storedFileName);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    await tmp.rename(target.path);

    final created = CustomReaderFont(
      id: id,
      displayName: displayName,
      familyName: familyName,
      fileName: storedFileName,
    );

    final current = List<CustomReaderFont>.from(await listFonts());
    current.add(created);
    await _writeManifest(current);
    return created;
  }

  Future<void> deleteFont(String fontId) async {
    final current = List<CustomReaderFont>.from(await listFonts());
    final idx = current.indexWhere((f) => f.id == fontId);
    if (idx == -1) {
      return;
    }
    final removed = current.removeAt(idx);
    final file = _fontFile(removed.fileName);
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    await _writeManifest(current);
  }

  File _fontFile(String fileName) =>
      File(p.join(paths.customFontsDir.path, p.basename(fileName)));

  Future<void> _writeManifest(List<CustomReaderFont> fonts) async {
    await paths.documentsRoot.create(recursive: true);
    final manifest = paths.customFontsManifestFile;
    final tmp = File('${manifest.path}.tmp');
    await tmp.writeAsString(
      jsonEncode([for (final f in fonts) f.toJson()]),
      flush: true,
    );
    await tmp.rename(manifest.path);
  }

  static String _deriveDisplayName(String fileName) {
    final base = p.basenameWithoutExtension(fileName).trim();
    if (base.isEmpty) {
      return '自訂字體';
    }
    final cleaned = base
        .replaceAll(RegExp(r'[-_]+'), ' ')
        .replaceAll(RegExp(r'\s{2,}'), ' ')
        .trim();
    return cleaned.length <= 24 ? cleaned : cleaned.substring(0, 24);
  }
}
