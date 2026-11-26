import 'dart:isolate';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../core/html_text.dart';
import '../../core/text_utils.dart';
import '../../domain/models/book.dart';
import '../../domain/models/parsed_book.dart';
import '../../domain/services/chapterizer.dart';
import 'safe_zip_reader.dart';

/// Thrown when an EPUB contains DRM protection (FairPlay, Adobe ADEPT, LCP,
/// etc.). ShuTianXia never attempts to circumvent DRM.
class DrmProtectedException implements Exception {
  const DrmProtectedException([
    this.message = '偵測到受 DRM 保護的 EPUB 檔案，本應用不支援也不會破解 DRM。',
  ]);

  final String message;

  @override
  String toString() => 'DrmProtectedException: $message';
}

/// Algorithms used solely for standard EPUB font obfuscation (not content DRM).
const Set<String> _benignFontObfuscationAlgorithms = {
  'http://www.idpf.org/2008/embedding',
  'http://ns.adobe.com/pdf/enc#rc',
};

/// Parses a DRM-free EPUB archive into a [ParsedBook] using [SafeZipArchive].
///
/// Prefer [parseEpubInIsolate] from application/UI flows so decompression,
/// XML parsing, and HTML sanitization run off the UI thread.
ParsedBook parseEpubBytes(
  Uint8List bytes, {
  required String fallbackTitle,
  bool extractGutenbergNotice = false,
  ZipSecurityLimits limits = ZipSecurityLimits.standard,
}) {
  final archive = SafeZipArchive.open(bytes, limits: limits);

  // 1. Refuse DRM-protected EPUBs immediately (Class X).
  _checkForDrm(archive);

  // 2. Locate OPF path from META-INF/container.xml.
  final containerKey = archive.findEntryCaseInsensitive(
    'META-INF/container.xml',
  );
  if (containerKey == null) {
    throw const FormatException('無效的 EPUB：缺少 META-INF/container.xml');
  }
  final containerXml = archive.readUtf8(containerKey);
  if (containerXml == null || containerXml.trim().isEmpty) {
    throw const FormatException('無效的 EPUB：container.xml 為空');
  }
  final opfPath = _extractOpfPath(containerXml);
  final opfEntry = archive.findEntryCaseInsensitive(opfPath);
  if (opfEntry == null) {
    throw FormatException('無效的 EPUB：找不到 OPF 套件檔 $opfPath');
  }
  final opfXml = archive.readUtf8(opfEntry);
  if (opfXml == null || opfXml.trim().isEmpty) {
    throw const FormatException('無效的 EPUB：OPF 套件檔為空');
  }

  final XmlDocument opfDoc;
  try {
    opfDoc = XmlDocument.parse(opfXml);
  } catch (error) {
    throw FormatException('無效的 EPUB OPF XML：$error');
  }

  final opfDir = p.posix.dirname(opfEntry);

  // 3. Extract metadata.
  final title = _firstMetadataText(opfDoc, 'title') ?? fallbackTitle.trim();
  final author = _firstMetadataText(opfDoc, 'creator') ?? '佚名';
  final language = _firstMetadataText(opfDoc, 'language') ?? 'zh';
  final description = _firstMetadataText(opfDoc, 'description') ?? '';

  // 4. Parse manifest (`id -> href` & `media-type`) and spine order.
  final manifestHref = <String, String>{};
  final manifestMediaType = <String, String>{};
  for (final item in _findElementsByLocalName(opfDoc, 'item')) {
    final id = item.getAttribute('id');
    final href = item.getAttribute('href');
    if (id != null && href != null && id.isNotEmpty && href.isNotEmpty) {
      manifestHref[id] = href;
      final mediaType = item.getAttribute('media-type') ?? '';
      manifestMediaType[id] = mediaType;
    }
  }

  final spineIds = <String>[];
  for (final itemref in _findElementsByLocalName(opfDoc, 'itemref')) {
    final idref = itemref.getAttribute('idref');
    final linear = itemref.getAttribute('linear')?.toLowerCase();
    if (idref != null && idref.isNotEmpty && linear != 'no') {
      spineIds.add(idref);
    }
  }

  // Fallback if spine was empty: take all HTML/XHTML manifest items in order.
  if (spineIds.isEmpty) {
    for (final entry in manifestMediaType.entries) {
      if (entry.value.contains('html')) {
        spineIds.add(entry.key);
      }
    }
  }

  // 5. Extract readable chapters from spine items.
  final rawChapters = <Chapter>[];
  final noticeParts = <String>[];

  for (final idref in spineIds) {
    final href = manifestHref[idref];
    if (href == null) {
      continue;
    }
    final mediaType = (manifestMediaType[idref] ?? '').toLowerCase();
    if (mediaType.isNotEmpty &&
        !mediaType.contains('html') &&
        !mediaType.contains('xml')) {
      continue;
    }

    final resolvedPath = _resolveZipHref(opfDir, href);
    final entryKey = archive.findEntryCaseInsensitive(resolvedPath);
    if (entryKey == null) {
      continue;
    }

    final htmlSource = archive.readUtf8(entryKey);
    if (htmlSource == null || htmlSource.trim().isEmpty) {
      continue;
    }

    var plainText = htmlToPlainText(htmlSource);
    if (plainText.isEmpty) {
      continue;
    }

    if (extractGutenbergNotice ||
        _looksLikeGutenbergLicenseSection(plainText)) {
      final extracted = extractGutenbergBoilerplate(plainText);
      if (extracted.licenseNotice != null) {
        noticeParts.add(extracted.licenseNotice!);
        plainText = extracted.cleanText;
      } else if (_isPureGutenbergBoilerplateChapter(plainText)) {
        noticeParts.add(plainText);
        continue;
      }
    }

    if (plainText.trim().isEmpty) {
      continue;
    }

    final heading =
        extractHtmlTitle(htmlSource) ?? '第 ${rawChapters.length + 1} 章';
    rawChapters.add(
      Chapter(
        id: 'ch-${rawChapters.length + 1}',
        title: heading,
        content: plainText,
      ),
    );
  }

  if (rawChapters.isEmpty) {
    throw const FormatException('EPUB 檔案中找不到可讀取的正文章節');
  }

  // If the entire book was packed into a single huge XHTML chapter, run
  // deterministic Chapterizer so long novels still have navigable chapters.
  final finalChapters =
      rawChapters.length == 1 && rawChapters.first.content.length > 8000
      ? Chapterizer.split(
          rawChapters.first.content,
          fallbackTitle: title.isEmpty ? '正文' : title,
        )
      : rawChapters;

  return ParsedBook(
    title: title.isEmpty ? '未命名書籍' : title,
    author: author.isEmpty ? '佚名' : author,
    language: language,
    description: description,
    chapters: finalChapters,
    licenseNotice: noticeParts.isEmpty ? null : noticeParts.join('\n\n---\n\n'),
  );
}

/// Runs [parseEpubBytes] inside a background Dart Isolate to keep UI smooth.
Future<ParsedBook> parseEpubInIsolate(
  Uint8List bytes, {
  required String fallbackTitle,
  bool extractGutenbergNotice = false,
  ZipSecurityLimits limits = ZipSecurityLimits.standard,
}) {
  return Isolate.run(
    () => parseEpubBytes(
      bytes,
      fallbackTitle: fallbackTitle,
      extractGutenbergNotice: extractGutenbergNotice,
      limits: limits,
    ),
  );
}

void _checkForDrm(SafeZipArchive archive) {
  if (archive.findEntryCaseInsensitive('META-INF/rights.xml') != null ||
      archive.findEntryCaseInsensitive('META-INF/license.lcpl') != null) {
    throw const DrmProtectedException();
  }

  final encKey = archive.findEntryCaseInsensitive('META-INF/encryption.xml');
  if (encKey == null) {
    return;
  }
  final encXml = archive.readUtf8(encKey);
  if (encXml == null || encXml.trim().isEmpty) {
    throw const DrmProtectedException();
  }

  try {
    final doc = XmlDocument.parse(encXml);
    final encryptedDataNodes = _findElementsByLocalName(doc, 'EncryptedData');
    if (encryptedDataNodes.isEmpty) {
      return;
    }
    for (final node in encryptedDataNodes) {
      final methodNodes = _findElementsByLocalName(node, 'EncryptionMethod');
      final algorithm = methodNodes.isEmpty
          ? null
          : methodNodes.first.getAttribute('Algorithm')?.toLowerCase().trim();
      if (algorithm == null ||
          !_benignFontObfuscationAlgorithms.contains(algorithm)) {
        throw const DrmProtectedException();
      }
    }
  } on DrmProtectedException {
    rethrow;
  } catch (_) {
    // Unparseable encryption.xml -> treat conservatively as DRM-protected.
    throw const DrmProtectedException();
  }
}

String _extractOpfPath(String containerXml) {
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(containerXml);
  } catch (error) {
    throw FormatException('無法解析 container.xml：$error');
  }
  for (final rootfile in _findElementsByLocalName(doc, 'rootfile')) {
    final fullPath = rootfile.getAttribute('full-path')?.trim();
    if (fullPath != null && fullPath.isNotEmpty) {
      return fullPath;
    }
  }
  throw const FormatException('container.xml 缺少 rootfile full-path');
}

String _resolveZipHref(String baseDir, String rawHref) {
  final strippedFragment = rawHref.split('#').first;
  String decoded;
  try {
    decoded = Uri.decodeComponent(strippedFragment);
  } catch (_) {
    decoded = strippedFragment;
  }
  final joined = (baseDir == '.' || baseDir.isEmpty)
      ? decoded
      : p.posix.join(baseDir, decoded);
  return p.posix.normalize(joined);
}

String? _firstMetadataText(XmlDocument doc, String localName) {
  for (final node in _findElementsByLocalName(doc, localName)) {
    final value = node.innerText.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (value.isNotEmpty) {
      return value;
    }
  }
  return null;
}

Iterable<XmlElement> _findElementsByLocalName(XmlNode root, String localName) {
  final target = localName.toLowerCase();
  return root.descendants.whereType<XmlElement>().where(
    (element) => element.name.local.toLowerCase() == target,
  );
}

bool _looksLikeGutenbergLicenseSection(String text) {
  return text.toUpperCase().contains('PROJECT GUTENBERG');
}

bool _isPureGutenbergBoilerplateChapter(String text) {
  final upper = text.toUpperCase();
  return upper.contains('THE FULL PROJECT GUTENBERG LICENSE') &&
      text.length < 30000;
}
