import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:uuid/uuid.dart';

import '../models/book.dart';
import '../models/parsed_book.dart';
import 'license_gate.dart';

/// Validates parsed content and [LicenseDecision] before creating an immutable
/// [Book] entity ready for persistence.
class BookFactory {
  BookFactory({String Function()? idGenerator, DateTime Function()? now})
    : _idGenerator = idGenerator ?? const Uuid().v4,
      _now = now ?? _utcNow;

  final String Function() _idGenerator;
  final DateTime Function() _now;

  static DateTime _utcNow() => DateTime.now().toUtc();

  /// Computes a deterministic SHA-256 digest over chapter text incrementally
  /// so multi-megabyte books never allocate a second full-book copy in memory.
  static String computeContentHash(List<Chapter> chapters) {
    final digestSink = _SingleDigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    const separatorBytes = <int>[0x0A, 0x2D, 0x2D, 0x2D, 0x0A]; // "\n---\n"
    for (final chapter in chapters) {
      hashSink.add(utf8.encode(chapter.content.trim()));
      hashSink.add(separatorBytes);
    }
    hashSink.close();
    return digestSink.digest.toString();
  }

  Book create({
    required ParsedBook parsed,
    required LicenseDecision decision,
    required BookSource source,
    required String sourceName,
    String? sourceUrl,
    String? sourceKey,
    DateTime? attestedAt,
    String? precomputedContentHash,
    int? precomputedWordCount,
  }) {
    if (!decision.canImportFullText) {
      throw LicenseException(decision.reason, decision: decision);
    }
    if (decision.licenseClass == LicenseClass.userOwned && attestedAt == null) {
      throw const LicenseException('使用者自帶檔案（B 類）必須記錄權利聲明時間（attestedAt）。');
    }
    if (parsed.chapters.isEmpty) {
      throw const FormatException(
        'ParsedBook must contain at least one chapter',
      );
    }

    final validChapters = <Chapter>[];
    for (var i = 0; i < parsed.chapters.length; i++) {
      final chapter = parsed.chapters[i];
      if (chapter.content.trim().isEmpty) {
        throw FormatException('Chapter at index $i has empty content');
      }
      validChapters.add(chapter);
    }

    final importedAt = _now().toUtc();
    final title = parsed.title.trim().isEmpty ? '未命名書籍' : parsed.title.trim();
    final author = parsed.author.trim().isEmpty ? '佚名' : parsed.author.trim();

    return Book(
      id: _idGenerator(),
      title: title,
      author: author,
      language: parsed.language.trim().isEmpty ? 'zh' : parsed.language.trim(),
      description: parsed.description.trim(),
      source: source,
      sourceUrl: sourceUrl,
      sourceKey: sourceKey,
      sourceName: sourceName,
      license: decision.licenseClass,
      licenseNotice: parsed.licenseNotice,
      attestedAt: attestedAt?.toUtc(),
      contentHash: precomputedContentHash ?? computeContentHash(validChapters),
      importedAt: importedAt,
      chapters: validChapters,
      precomputedWordCount: precomputedWordCount,
    );
  }
}

class _SingleDigestSink implements Sink<Digest> {
  Digest? _digest;

  Digest get digest => _digest!;

  @override
  void add(Digest data) {
    _digest = data;
  }

  @override
  void close() {}
}
