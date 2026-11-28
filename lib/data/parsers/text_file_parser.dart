import 'dart:isolate';
import 'dart:typed_data';

import '../../core/encoding.dart';
import '../../core/text_utils.dart';
import '../../domain/models/parsed_book.dart';
import '../../domain/services/chapterizer.dart';
import 'safe_zip_reader.dart';

/// Maximum allowed raw byte size for local or downloaded plain-text imports (200 MB).
const int maxPlainTextImportBytes = 200 * 1024 * 1024;

/// Synchronously parses plain-text book bytes into a [ParsedBook].
///
/// Prefer [parseTextInIsolate] from application/UI flows so multi-MB files
/// never block the main UI isolate.
ParsedBook parseTextBytes(
  Uint8List bytes, {
  required String fallbackTitle,
  String author = '佚名',
  String language = 'zh-Hant',
  bool preferTraditional = true,
  bool extractGutenbergNotice = false,
  int maxBytes = maxPlainTextImportBytes,
}) {
  if (bytes.isEmpty) {
    throw const FormatException('TXT 檔案內容為空');
  }
  if (bytes.length > maxBytes) {
    throw ArchiveSecurityException('文字檔超過安全大小上限（$maxBytes bytes）。');
  }

  final decoded = decodeTextBytes(bytes, preferTraditional: preferTraditional);
  final extracted = extractGutenbergNotice
      ? extractGutenbergBoilerplate(decoded.text)
      : BoilerplateExtractionResult(cleanText: normalizeBookText(decoded.text));

  if (extracted.cleanText.isEmpty) {
    throw const FormatException('TXT 檔案沒有可讀取的正文內容');
  }

  final title = fallbackTitle.trim().isEmpty ? '未命名書籍' : fallbackTitle.trim();
  final chapters = Chapterizer.split(extracted.cleanText, fallbackTitle: title);

  return ParsedBook(
    title: title,
    author: author,
    language: language,
    chapters: chapters,
    licenseNotice: extracted.licenseNotice,
  );
}

/// Runs [parseTextBytes] inside a background Dart Isolate to prevent UI jank.
Future<ParsedBook> parseTextInIsolate(
  Uint8List bytes, {
  required String fallbackTitle,
  String author = '佚名',
  String language = 'zh-Hant',
  bool preferTraditional = true,
  bool extractGutenbergNotice = false,
  int maxBytes = maxPlainTextImportBytes,
}) {
  return Isolate.run(
    () => parseTextBytes(
      bytes,
      fallbackTitle: fallbackTitle,
      author: author,
      language: language,
      preferTraditional: preferTraditional,
      extractGutenbergNotice: extractGutenbergNotice,
      maxBytes: maxBytes,
    ),
  );
}
