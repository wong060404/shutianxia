import 'package:meta/meta.dart';

import 'audio_models.dart';
import 'schema_version.dart';

/// Origin type of an imported book.
enum BookSource {
  gutenberg,
  wikisource,
  internetArchive,
  webImport,
  bookSource,
  localEpub,
  localTxt,
  bookPack;

  static BookSource fromName(String? value) {
    return switch (value) {
      'gutenberg' => BookSource.gutenberg,
      'wikisource' => BookSource.wikisource,
      'internetArchive' => BookSource.internetArchive,
      'webImport' => BookSource.webImport,
      'bookSource' => BookSource.bookSource,
      'localEpub' => BookSource.localEpub,
      'localTxt' => BookSource.localTxt,
      'bookPack' => BookSource.bookPack,
      _ => throw FormatException('Unknown BookSource: $value'),
    };
  }
}

/// Deterministic license classification controlled strictly by LicenseGate.
enum LicenseClass {
  publicDomain,
  userOwned,
  officialSample,
  metadataOnly,
  blocked;

  static LicenseClass fromName(String? value) {
    return switch (value) {
      'publicDomain' => LicenseClass.publicDomain,
      'userOwned' => LicenseClass.userOwned,
      'officialSample' => LicenseClass.officialSample,
      'metadataOnly' => LicenseClass.metadataOnly,
      'blocked' => LicenseClass.blocked,
      _ => throw FormatException('Unknown LicenseClass: $value'),
    };
  }
}

/// Counts CJK ideographs individually and Latin/numeric tokens by word boundary
/// in a single zero-allocation pass so multi-megabyte books never stall the UI.
int countBookWords(String text) {
  final len = text.length;
  if (len == 0) {
    return 0;
  }
  var count = 0;
  var inNonCjkToken = false;
  for (var i = 0; i < len; i++) {
    final c = text.codeUnitAt(i);
    if ((c >= 0x3400 && c <= 0x9FFF) || (c >= 0xF900 && c <= 0xFAFF)) {
      count++;
      inNonCjkToken = false;
    } else if (_isWhitespaceCodeUnit(c)) {
      inNonCjkToken = false;
    } else if (!inNonCjkToken) {
      count++;
      inNonCjkToken = true;
    }
  }
  return count;
}

bool _isWhitespaceCodeUnit(int c) {
  return c == 0x20 ||
      c == 0x0A ||
      c == 0x0D ||
      c == 0x09 ||
      c == 0x0B ||
      c == 0x0C ||
      c == 0xA0 ||
      c == 0x3000 ||
      c == 0xFEFF;
}

/// A single chapter whose [content] is plain reading text
/// (paragraphs separated by `\n\n`).
///
/// AI title suggestions update [title] while preserving [originalTitle], and
/// AI/rule book organization updates [content] while preserving
/// [originalContent] so users can restore the verbatim original in one tap.
@immutable
class Chapter {
  const Chapter({
    required this.id,
    required this.title,
    required this.content,
    this.originalTitle,
    this.originalContent,
  });

  final String id;
  final String title;
  final String? originalTitle;
  final String content;
  final String? originalContent;

  int get characterCount => content.length;
  int get wordCount => countBookWords(content);
  bool get hasAiTitleOverride =>
      originalTitle != null && originalTitle != title;
  bool get hasOrganizedContent =>
      originalContent != null && originalContent != content;

  /// Returns a copy with an AI-suggested title while backing up the original
  /// title if it has not already been backed up. Never modifies [content].
  Chapter withAiTitle(String suggestedTitle) {
    final cleaned = suggestedTitle.trim();
    if (cleaned.isEmpty) {
      return this;
    }
    return Chapter(
      id: id,
      title: cleaned,
      originalTitle: originalTitle ?? title,
      content: content,
      originalContent: originalContent,
    );
  }

  /// Restores the chapter title to [originalTitle] if an AI override exists.
  Chapter restoreOriginalTitle() {
    if (originalTitle == null) {
      return this;
    }
    return Chapter(
      id: id,
      title: originalTitle!,
      originalTitle: null,
      content: content,
      originalContent: originalContent,
    );
  }

  /// Returns a copy with organized/cleaned [cleanedContent] while backing up
  /// the verbatim original content if it has not already been backed up.
  Chapter withOrganizedContent(String cleanedContent) {
    final normalized = cleanedContent.trim();
    if (normalized.isEmpty || normalized == content) {
      return this;
    }
    return Chapter(
      id: id,
      title: title,
      originalTitle: originalTitle,
      content: normalized,
      originalContent: originalContent ?? content,
    );
  }

  /// Restores the chapter body to [originalContent] if an organized copy exists.
  Chapter restoreOriginalContent() {
    if (originalContent == null) {
      return this;
    }
    return Chapter(
      id: id,
      title: title,
      originalTitle: originalTitle,
      content: originalContent!,
      originalContent: null,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    if (originalTitle != null) 'originalTitle': originalTitle,
    'content': content,
    if (originalContent != null) 'originalContent': originalContent,
  };

  factory Chapter.fromJson(Map<String, dynamic> json) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final title = (json['title'] as String?)?.trim() ?? '';
    final content = (json['content'] as String?) ?? '';
    if (id.isEmpty || content.trim().isEmpty) {
      throw const FormatException('Chapter requires non-empty id and content');
    }
    return Chapter(
      id: id,
      title: title.isEmpty ? id : title,
      originalTitle: json['originalTitle'] as String?,
      content: content,
      originalContent: json['originalContent'] as String?,
    );
  }
}

/// Complete local book representation persisted in `user_books/<id>.json` or
/// `catalog_books/<id>.json`.
@immutable
class Book {
  Book({
    this.schemaVersion = currentSchemaVersion,
    required this.id,
    required this.title,
    required this.author,
    required this.language,
    this.description = '',
    required this.source,
    this.sourceUrl,
    this.sourceKey,
    required this.sourceName,
    required this.license,
    this.licenseNotice,
    this.attestedAt,
    required this.contentHash,
    required this.importedAt,
    this.lastOpenedAt,
    required List<Chapter> chapters,
    this.audiobookCast,
    this._precomputedWordCount,
  }) : chapters = List<Chapter>.unmodifiable(chapters) {
    if (this.chapters.isEmpty) {
      throw const FormatException('Book must contain at least one chapter');
    }
  }

  final int schemaVersion;
  final String id;
  final String title;
  final String author;
  final String language;
  final String description;
  final BookSource source;
  final String? sourceUrl;
  final String? sourceKey;
  final String sourceName;
  final LicenseClass license;

  /// Original license/boilerplate notice (e.g. Project Gutenberg header/footer)
  /// preserved for legal attribution and compliant BookPack export.
  final String? licenseNotice;

  /// UTC timestamp when the user confirmed legal ownership for B-class imports.
  final DateTime? attestedAt;

  /// SHA-256 hex digest of normalized book text used for duplicate detection.
  final String contentHash;
  final DateTime importedAt;
  final DateTime? lastOpenedAt;
  final List<Chapter> chapters;

  /// Reserved optional multi-role voice cast configuration for audiobook mode.
  final AudiobookCast? audiobookCast;
  final int? _precomputedWordCount;

  /// Cached total word count across all chapters so repeated UI rebuilds never
  /// rescan multi-megabyte books on the main thread.
  late final int wordCount =
      _precomputedWordCount ?? chapters.fold(0, (sum, c) => sum + c.wordCount);

  Book copyWith({
    String? title,
    String? author,
    String? description,
    DateTime? lastOpenedAt,
    List<Chapter>? chapters,
    AudiobookCast? audiobookCast,
  }) {
    return Book(
      schemaVersion: schemaVersion,
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      language: language,
      description: description ?? this.description,
      source: source,
      sourceUrl: sourceUrl,
      sourceKey: sourceKey,
      sourceName: sourceName,
      license: license,
      licenseNotice: licenseNotice,
      attestedAt: attestedAt,
      contentHash: contentHash,
      importedAt: importedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      chapters: chapters ?? this.chapters,
      audiobookCast: audiobookCast ?? this.audiobookCast,
    );
  }

  BookSummary toSummary({double progress = 0.0}) {
    return BookSummary(
      id: id,
      title: title,
      author: author,
      language: language,
      source: source,
      sourceKey: sourceKey,
      contentHash: contentHash,
      license: license,
      importedAt: importedAt,
      lastOpenedAt: lastOpenedAt,
      chapterCount: chapters.length,
      wordCount: wordCount,
      progress: progress.clamp(0.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'id': id,
    'title': title,
    'author': author,
    'language': language,
    'description': description,
    'source': source.name,
    'sourceUrl': sourceUrl,
    'sourceKey': sourceKey,
    'sourceName': sourceName,
    'license': license.name,
    'licenseNotice': licenseNotice,
    'attestedAt': attestedAt?.toUtc().toIso8601String(),
    'contentHash': contentHash,
    'importedAt': importedAt.toUtc().toIso8601String(),
    'lastOpenedAt': lastOpenedAt?.toUtc().toIso8601String(),
    'chapters': chapters.map((c) => c.toJson()).toList(),
    if (audiobookCast != null) 'audiobookCast': audiobookCast!.toJson(),
  };

  factory Book.fromJson(Map<String, dynamic> json) {
    final version = validateSchemaVersion(json['schemaVersion']);
    final rawChapters = (json['chapters'] as List<dynamic>?) ?? const [];
    if (rawChapters.isEmpty) {
      throw const FormatException('Book JSON contains empty chapters');
    }
    return Book(
      schemaVersion: version == 0 ? currentSchemaVersion : version,
      id: json['id'] as String,
      title: json['title'] as String,
      author: (json['author'] as String?) ?? '',
      language: (json['language'] as String?) ?? 'zh',
      description: (json['description'] as String?) ?? '',
      source: BookSource.fromName(json['source'] as String?),
      sourceUrl: json['sourceUrl'] as String?,
      sourceKey: json['sourceKey'] as String?,
      sourceName: (json['sourceName'] as String?) ?? '',
      license: LicenseClass.fromName(json['license'] as String?),
      licenseNotice: json['licenseNotice'] as String?,
      attestedAt: json['attestedAt'] == null
          ? null
          : DateTime.parse(json['attestedAt'] as String).toUtc(),
      contentHash: (json['contentHash'] as String?) ?? '',
      importedAt: DateTime.parse(json['importedAt'] as String).toUtc(),
      lastOpenedAt: json['lastOpenedAt'] == null
          ? null
          : DateTime.parse(json['lastOpenedAt'] as String).toUtc(),
      chapters: rawChapters
          .map((e) => Chapter.fromJson(e as Map<String, dynamic>))
          .toList(),
      audiobookCast: json['audiobookCast'] == null
          ? null
          : AudiobookCast.fromJson(
              json['audiobookCast'] as Map<String, dynamic>,
            ),
    );
  }
}

/// Lightweight library listing projection stored in `library.json`.
/// Never contains chapter content.
@immutable
class BookSummary {
  const BookSummary({
    required this.id,
    required this.title,
    required this.author,
    required this.language,
    required this.source,
    this.sourceKey,
    required this.contentHash,
    required this.license,
    required this.importedAt,
    this.lastOpenedAt,
    required this.chapterCount,
    required this.wordCount,
    this.progress = 0.0,
  });

  final String id;
  final String title;
  final String author;
  final String language;
  final BookSource source;
  final String? sourceKey;
  final String contentHash;
  final LicenseClass license;
  final DateTime importedAt;
  final DateTime? lastOpenedAt;
  final int chapterCount;
  final int wordCount;
  final double progress;

  BookSummary copyWith({
    String? title,
    String? author,
    DateTime? lastOpenedAt,
    int? chapterCount,
    int? wordCount,
    double? progress,
  }) {
    return BookSummary(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      language: language,
      source: source,
      sourceKey: sourceKey,
      contentHash: contentHash,
      license: license,
      importedAt: importedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      chapterCount: chapterCount ?? this.chapterCount,
      wordCount: wordCount ?? this.wordCount,
      progress: (progress ?? this.progress).clamp(0.0, 1.0),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'language': language,
    'source': source.name,
    'sourceKey': sourceKey,
    'contentHash': contentHash,
    'license': license.name,
    'importedAt': importedAt.toUtc().toIso8601String(),
    'lastOpenedAt': lastOpenedAt?.toUtc().toIso8601String(),
    'chapterCount': chapterCount,
    'wordCount': wordCount,
    'progress': progress,
  };

  factory BookSummary.fromJson(Map<String, dynamic> json) {
    return BookSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      author: (json['author'] as String?) ?? '',
      language: (json['language'] as String?) ?? 'zh',
      source: BookSource.fromName(json['source'] as String?),
      sourceKey: json['sourceKey'] as String?,
      contentHash: (json['contentHash'] as String?) ?? '',
      license: LicenseClass.fromName(json['license'] as String?),
      importedAt: DateTime.parse(json['importedAt'] as String).toUtc(),
      lastOpenedAt: json['lastOpenedAt'] == null
          ? null
          : DateTime.parse(json['lastOpenedAt'] as String).toUtc(),
      chapterCount: (json['chapterCount'] as num).toInt(),
      wordCount: (json['wordCount'] as num).toInt(),
      progress: ((json['progress'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
    );
  }
}

/// Shared reading and audiobook progress anchored strictly by [charOffset].
@immutable
class ReadingProgress {
  const ReadingProgress({
    required this.bookId,
    required this.chapterIndex,
    required this.charOffset,
    required this.percent,
    this.lastPlaybackMode = PlaybackMode.read,
    required this.updatedAt,
  });

  final String bookId;
  final int chapterIndex;
  final int charOffset;
  final double percent;
  final PlaybackMode lastPlaybackMode;
  final DateTime updatedAt;

  Map<String, dynamic> toJson() => {
    'bookId': bookId,
    'chapterIndex': chapterIndex,
    'charOffset': charOffset,
    'percent': percent.clamp(0.0, 1.0),
    'lastPlaybackMode': lastPlaybackMode.name,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory ReadingProgress.fromJson(Map<String, dynamic> json) {
    return ReadingProgress(
      bookId: json['bookId'] as String,
      chapterIndex: (json['chapterIndex'] as num).toInt(),
      charOffset: (json['charOffset'] as num).toInt(),
      percent: ((json['percent'] as num?)?.toDouble() ?? 0.0).clamp(0.0, 1.0),
      lastPlaybackMode: PlaybackMode.fromName(
        json['lastPlaybackMode'] as String?,
      ),
      updatedAt: DateTime.parse(json['updatedAt'] as String).toUtc(),
    );
  }
}
