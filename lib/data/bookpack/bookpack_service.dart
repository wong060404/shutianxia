import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../../core/html_text.dart';
import '../../domain/models/book.dart';
import '../../domain/models/parsed_book.dart';
import '../local/storage_paths.dart';
import '../parsers/safe_zip_reader.dart';

/// How Project Gutenberg-sourced books are exported to obey Project Gutenberg's
/// Trademark License:
/// - [includeLicenseNotice]: includes full preserved `OEBPS/license.xhtml`
///   and keeps `"Project Gutenberg"` attribution.
/// - [stripTrademark]: removes all `"Project Gutenberg"` trademark references
///   and emits a clean public-domain archive without the PG brand.
enum BookPackGutenbergMode { includeLicenseNotice, stripTrademark }

/// Result of importing a `.wbook.zip` BookPack archive.
///
/// Security invariant: this only produces a [ParsedBook]. Callers MUST still
/// pass it through `LicenseGate.evaluateBookPack(attested: true)` and
/// `BookFactory.create(...)` before persisting to the library.
class BookPackImportResult {
  const BookPackImportResult({
    required this.parsedBook,
    required this.integrityVerified,
    required this.declaredHash,
    required this.computedHash,
    required this.formatVersion,
  });

  final ParsedBook parsedBook;
  final bool integrityVerified;
  final String declaredHash;
  final String computedHash;
  final String formatVersion;
}

/// Exports and imports portable EPUB-3-compatible BookPack archives (`.wbook.zip`).
class BookPackService {
  const BookPackService._();

  static const String currentFormat = 'shutianxia/1';
  static const Set<String> supportedFormats = {'shutianxia/1', 'weavebook/1'};
  static const String epubMimeType = 'application/epub+zip';
  static const Uuid _uuid = Uuid();

  /// Computes a deterministic SHA-256 canonical integrity hash over book
  /// metadata and chapter titles/content.
  static String computeCanonicalHash({
    required String title,
    required String author,
    required String language,
    required List<Chapter> chapters,
  }) {
    final buffer = StringBuffer()
      ..writeln(title.trim())
      ..writeln(author.trim())
      ..writeln(language.trim());
    for (final chapter in chapters) {
      buffer
        ..writeln(chapter.title.trim())
        ..writeln(chapter.content.trim())
        ..writeln('---');
    }
    return sha256.convert(utf8.encode(buffer.toString())).toString();
  }

  /// Synchronously encodes [book] into a compliant `.wbook.zip` byte buffer.
  static Uint8List exportBytes(
    Book book, {
    BookPackGutenbergMode gutenbergMode =
        BookPackGutenbergMode.includeLicenseNotice,
  }) {
    final isGutenberg = book.source == BookSource.gutenberg;
    final hasValidNotice =
        book.licenseNotice != null && book.licenseNotice!.trim().isNotEmpty;

    // Enforce Project Gutenberg Trademark License compliance:
    // ONLY retain "Project Gutenberg" trademark if full license.xhtml is bundled.
    final includeLicensePage =
        isGutenberg &&
        gutenbergMode == BookPackGutenbergMode.includeLicenseNotice &&
        hasValidNotice;
    final stripPgTrademark = isGutenberg && !includeLicensePage;

    final exportedSourceName = stripPgTrademark
        ? '公版書'
        : (book.sourceName.isEmpty ? '本地匯入' : book.sourceName);
    final exportedSourceUrl = stripPgTrademark ? null : book.sourceUrl;
    final exportedDescription = stripPgTrademark
        ? _stripGutenbergBrand(book.description)
        : book.description;

    final canonicalHash = computeCanonicalHash(
      title: book.title,
      author: book.author,
      language: book.language,
      chapters: book.chapters,
    );

    final archive = Archive();

    // 1. FIRST entry MUST be uncompressed `mimetype` (`application/epub+zip`).
    final mimeBytes = utf8.encode(epubMimeType);
    archive.addFile(
      ArchiveFile.noCompress('mimetype', mimeBytes.length, mimeBytes),
    );

    // 2. Build chapter entries & manifest index.
    final chapterEntries = <Map<String, dynamic>>[];
    final chapterFiles = <ArchiveFile>[];
    for (var i = 0; i < book.chapters.length; i++) {
      final chapter = book.chapters[i];
      final fileName = 'chapter-${(i + 1).toString().padLeft(4, '0')}.xhtml';
      chapterEntries.add({
        'index': i,
        'id': chapter.id,
        'title': chapter.title,
        if (chapter.originalTitle != null)
          'originalTitle': chapter.originalTitle,
        'href': fileName,
      });
      chapterFiles.add(
        ArchiveFile.string(
          'OEBPS/$fileName',
          _buildChapterXhtml(
            title: chapter.title,
            language: book.language,
            content: chapter.content,
          ),
        ),
      );
    }

    // 3. `manifest.json`
    final manifest = {
      'format': currentFormat,
      'id': book.id,
      'title': book.title,
      'author': book.author,
      'language': book.language,
      'description': exportedDescription,
      'source': stripPgTrademark ? 'publicDomain' : book.source.name,
      if (exportedSourceUrl != null) 'sourceUrl': exportedSourceUrl,
      'sourceName': exportedSourceName,
      'license': book.license.name,
      'hasLicenseNotice': includeLicensePage,
      'importedAt': book.importedAt.toUtc().toIso8601String(),
      'chapterCount': book.chapters.length,
      'canonicalHash': canonicalHash,
      'chapters': chapterEntries,
    };
    archive.addFile(
      ArchiveFile.string(
        'manifest.json',
        const JsonEncoder.withIndent('  ').convert(manifest),
      ),
    );

    // 4. `META-INF/container.xml`
    archive.addFile(
      ArchiveFile.string(
        'META-INF/container.xml',
        '''<?xml version="1.0" encoding="UTF-8"?>
<container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container">
  <rootfiles>
    <rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/>
  </rootfiles>
</container>
''',
      ),
    );

    // 5. `OEBPS/content.opf`, `style.css`, `nav.xhtml`
    archive.addFile(
      ArchiveFile.string(
        'OEBPS/content.opf',
        _buildOpf(
          book: book,
          description: exportedDescription,
          chapterEntries: chapterEntries,
          includeLicensePage: includeLicensePage,
        ),
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'OEBPS/style.css',
        'body { font-family: serif; line-height: 1.75; margin: 1.2em; }\n'
            'h1 { font-size: 1.35em; margin-bottom: 1em; }\n'
            'p { margin: 0 0 1em 0; text-indent: 2em; }\n',
      ),
    );
    archive.addFile(
      ArchiveFile.string(
        'OEBPS/nav.xhtml',
        _buildNavXhtml(
          book: book,
          chapterEntries: chapterEntries,
          includeLicensePage: includeLicensePage,
        ),
      ),
    );

    // 6. Chapter XHTML files
    for (final file in chapterFiles) {
      archive.addFile(file);
    }

    // 7. Optional Project Gutenberg license page (when retaining PG attribution)
    if (includeLicensePage) {
      archive.addFile(
        ArchiveFile.string(
          'OEBPS/license.xhtml',
          _buildChapterXhtml(
            title: '授權聲明（License Notice）',
            language: book.language,
            content: book.licenseNotice!,
          ),
        ),
      );
    }

    return Uint8List.fromList(ZipEncoder().encode(archive));
  }

  /// Exports [book] inside a background Isolate and atomically writes the
  /// `.wbook.zip` archive into `Caches/shutianxia/packs/`.
  static Future<File> exportToCacheFile({
    required Book book,
    required StoragePaths paths,
    BookPackGutenbergMode gutenbergMode =
        BookPackGutenbergMode.includeLicenseNotice,
  }) async {
    final zipBytes = await Isolate.run(
      () => exportBytes(book, gutenbergMode: gutenbergMode),
    );

    await paths.packsCacheDir.create(recursive: true);
    final target = paths.bookPackCacheFile(book.id);
    final tmp = File('${target.path}.${_uuid.v4()}.tmp');
    try {
      await tmp.writeAsBytes(zipBytes, flush: true);
      if (Platform.isWindows && await target.exists()) {
        await target.delete();
      }
      await tmp.rename(target.path);
      return target;
    } catch (_) {
      if (await tmp.exists()) {
        try {
          await tmp.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  /// Synchronously parses and verifies a `.wbook.zip` BookPack archive.
  static BookPackImportResult importBytes(
    Uint8List bytes, {
    ZipSecurityLimits limits = ZipSecurityLimits.standard,
  }) {
    final archive = SafeZipArchive.open(bytes, limits: limits);

    // 1. Validate first entry is `mimetype` with exact EPUB media type.
    if (archive.orderedNames.isEmpty ||
        archive.orderedNames.first != 'mimetype') {
      throw const FormatException('無效的 BookPack：首個項目必須為 mimetype');
    }
    final mime = archive.readUtf8('mimetype')?.trim();
    if (mime != epubMimeType) {
      throw FormatException('無效的 BookPack mimetype：$mime');
    }

    // 2. Parse and validate `manifest.json`.
    final manifestRaw = archive.readUtf8('manifest.json');
    if (manifestRaw == null || manifestRaw.trim().isEmpty) {
      throw const FormatException('無效的 BookPack：缺少 manifest.json');
    }
    final Object? decodedManifest;
    try {
      decodedManifest = jsonDecode(manifestRaw);
    } catch (error) {
      throw FormatException('manifest.json 解析失敗：$error');
    }
    if (decodedManifest is! Map<String, dynamic>) {
      throw const FormatException('manifest.json 結構無效');
    }

    final formatVersion = (decodedManifest['format'] as String?)?.trim() ?? '';
    if (!supportedFormats.contains(formatVersion)) {
      throw FormatException('不支援的 BookPack 格式版本：$formatVersion');
    }

    final title = (decodedManifest['title'] as String?)?.trim() ?? '未命名書籍';
    final author = (decodedManifest['author'] as String?)?.trim() ?? '佚名';
    final language = (decodedManifest['language'] as String?)?.trim() ?? 'zh';
    final description =
        (decodedManifest['description'] as String?)?.trim() ?? '';
    final declaredHash =
        (decodedManifest['canonicalHash'] as String?)?.trim() ?? '';

    final rawChapters =
        (decodedManifest['chapters'] as List<dynamic>?) ?? const [];
    if (rawChapters.isEmpty) {
      throw const FormatException('BookPack 不包含任何章節');
    }

    final chapters = <Chapter>[];
    for (var i = 0; i < rawChapters.length; i++) {
      final entry = rawChapters[i];
      if (entry is! Map<String, dynamic>) {
        continue;
      }
      final href = (entry['href'] as String?)?.trim() ?? '';
      if (href.isEmpty) {
        continue;
      }
      final xhtml = archive.readUtf8('OEBPS/$href');
      if (xhtml == null || xhtml.trim().isEmpty) {
        throw FormatException('BookPack 缺少章節檔案：OEBPS/$href');
      }
      final chapterTitle =
          (entry['title'] as String?)?.trim() ??
          extractHtmlTitle(xhtml) ??
          '第 ${i + 1} 章';
      final content = _extractChapterBodyPlainText(xhtml, chapterTitle);
      if (content.isEmpty) {
        throw FormatException('BookPack 章節內容為空：OEBPS/$href');
      }
      chapters.add(
        Chapter(
          id: (entry['id'] as String?)?.trim().isNotEmpty == true
              ? (entry['id'] as String).trim()
              : 'ch-${i + 1}',
          title: chapterTitle,
          originalTitle: entry['originalTitle'] as String?,
          content: content,
        ),
      );
    }

    if (chapters.isEmpty) {
      throw const FormatException('BookPack 沒有可讀取的有效章節');
    }

    String? licenseNotice;
    if (archive.hasEntry('OEBPS/license.xhtml')) {
      final licenseXhtml = archive.readUtf8('OEBPS/license.xhtml');
      if (licenseXhtml != null && licenseXhtml.trim().isNotEmpty) {
        licenseNotice = _extractChapterBodyPlainText(
          licenseXhtml,
          '授權聲明（License Notice）',
        );
      }
    }

    final computedHash = computeCanonicalHash(
      title: title,
      author: author,
      language: language,
      chapters: chapters,
    );

    return BookPackImportResult(
      parsedBook: ParsedBook(
        title: title,
        author: author,
        language: language,
        description: description,
        chapters: chapters,
        licenseNotice: licenseNotice,
      ),
      integrityVerified:
          declaredHash.isNotEmpty && declaredHash == computedHash,
      declaredHash: declaredHash,
      computedHash: computedHash,
      formatVersion: formatVersion,
    );
  }

  /// Runs [importBytes] inside a background Dart Isolate.
  static Future<BookPackImportResult> importInIsolate(
    Uint8List bytes, {
    ZipSecurityLimits limits = ZipSecurityLimits.standard,
  }) {
    return Isolate.run(() => importBytes(bytes, limits: limits));
  }

  static String _extractChapterBodyPlainText(String xhtml, String heading) {
    // Strip the generated <h1>...</h1> heading wrapper so round-trip chapter
    // content matches original Chapter.content verbatim for canonicalHash!
    final withoutH1 = xhtml.replaceFirst(
      RegExp(r'<h1[^>]*>.*?</h1>', dotAll: true, caseSensitive: false),
      '',
    );
    final plain = htmlToPlainText(withoutH1);
    if (plain.isNotEmpty) {
      return plain;
    }
    return htmlToPlainText(xhtml);
  }

  static String _buildChapterXhtml({
    required String title,
    required String language,
    required String content,
  }) {
    final escapedTitle = _escapeXml(title);
    final escapedLang = _escapeXml(language.isEmpty ? 'zh' : language);
    final paragraphs = content
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty);

    final body = StringBuffer();
    for (final paragraph in paragraphs) {
      final escapedLines = paragraph.split('\n').map(_escapeXml).join('<br/>');
      body.writeln('    <p>$escapedLines</p>');
    }

    return '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xml:lang="$escapedLang" lang="$escapedLang">
  <head>
    <meta charset="utf-8"/>
    <title>$escapedTitle</title>
    <link rel="stylesheet" type="text/css" href="style.css"/>
  </head>
  <body>
    <h1>$escapedTitle</h1>
$body  </body>
</html>
''';
  }

  static String _buildOpf({
    required Book book,
    required String description,
    required List<Map<String, dynamic>> chapterEntries,
    required bool includeLicensePage,
  }) {
    final manifestItems = StringBuffer()
      ..writeln(
        '    <item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="nav"/>',
      )
      ..writeln(
        '    <item id="style" href="style.css" media-type="text/css"/>',
      );
    final spineItems = StringBuffer();

    for (var i = 0; i < chapterEntries.length; i++) {
      final href = _escapeXml(chapterEntries[i]['href'] as String);
      final itemId = 'ch-${i + 1}';
      manifestItems.writeln(
        '    <item id="$itemId" href="$href" media-type="application/xhtml+xml"/>',
      );
      spineItems.writeln('    <itemref idref="$itemId"/>');
    }
    if (includeLicensePage) {
      manifestItems.writeln(
        '    <item id="license" href="license.xhtml" media-type="application/xhtml+xml"/>',
      );
      spineItems.writeln('    <itemref idref="license"/>');
    }

    return '''<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0" unique-identifier="book-id">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:identifier id="book-id">urn:uuid:${_escapeXml(book.id)}</dc:identifier>
    <dc:title>${_escapeXml(book.title)}</dc:title>
    <dc:creator>${_escapeXml(book.author)}</dc:creator>
    <dc:language>${_escapeXml(book.language)}</dc:language>
    <dc:description>${_escapeXml(description)}</dc:description>
  </metadata>
  <manifest>
$manifestItems  </manifest>
  <spine>
$spineItems  </spine>
</package>
''';
  }

  static String _buildNavXhtml({
    required Book book,
    required List<Map<String, dynamic>> chapterEntries,
    required bool includeLicensePage,
  }) {
    final items = StringBuffer();
    for (final entry in chapterEntries) {
      final href = _escapeXml(entry['href'] as String);
      final title = _escapeXml(entry['title'] as String);
      items.writeln('        <li><a href="$href">$title</a></li>');
    }
    if (includeLicensePage) {
      items.writeln(
        '        <li><a href="license.xhtml">授權聲明（License Notice）</a></li>',
      );
    }

    return '''<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE html>
<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">
  <head>
    <meta charset="utf-8"/>
    <title>${_escapeXml(book.title)}</title>
  </head>
  <body>
    <nav epub:type="toc">
      <h1>目錄</h1>
      <ol>
$items      </ol>
    </nav>
  </body>
</html>
''';
  }

  static String _stripGutenbergBrand(String text) {
    return text
        .replaceAll(
          RegExp(r'Project\s+Gutenberg(?:-tm|™)?', caseSensitive: false),
          '公版書庫',
        )
        .trim();
  }

  static String _escapeXml(String input) {
    return input
        .replaceAll('&', '&amp;')
        .replaceAll('<', '&lt;')
        .replaceAll('>', '&gt;')
        .replaceAll('"', '&quot;')
        .replaceAll("'", '&#39;');
  }
}
