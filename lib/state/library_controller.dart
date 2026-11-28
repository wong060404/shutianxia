import 'dart:io';

import 'package:flutter/foundation.dart';

import '../data/bookpack/bookpack_service.dart';
import '../data/local/library_store.dart';
import '../data/local/progress_store.dart';
import '../data/parsers/epub_parser.dart';
import '../data/parsers/safe_zip_reader.dart';
import '../data/parsers/text_file_parser.dart';
import '../data/remote/ai_client.dart';
import '../data/remote/catalog_registry.dart';
import '../data/remote/internet_archive_client.dart';
import '../data/remote/web_book_extractor.dart';
import '../data/remote/wikisource_client.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/book.dart';
import '../domain/models/catalog_book.dart';
import '../domain/models/parsed_book.dart';
import '../domain/services/book_factory.dart';
import '../domain/services/catalog_client.dart';
import '../domain/services/license_gate.dart';
import '../domain/services/web_book_cleaning.dart';
import 'settings_controller.dart';

/// Outcome of an import attempt so UI can cleanly handle success, duplicate
/// detection prompts, or BookPack integrity warnings.
class BookImportOutcome {
  const BookImportOutcome({
    this.importedBook,
    this.duplicateOf,
    this.bookPackIntegrityWarning = false,
    this.errorMessage,
  });

  final Book? importedBook;
  final BookSummary? duplicateOf;
  final bool bookPackIntegrityWarning;
  final String? errorMessage;

  bool get isSuccess => importedBook != null;
  bool get isDuplicate => duplicateOf != null && importedBook == null;
}

/// Manages the local library index (`library.json`), reading progress map,
/// catalog/local/web/BookPack imports, exports, and book deletions.
class LibraryController extends ChangeNotifier {
  LibraryController({
    required this._libraryStore,
    required this._progressStore,
    required this._catalogRegistry,
    LicenseGate? licenseGate,
    BookFactory? bookFactory,
    WebBookExtractor? webBookExtractor,
    this._aiStructurer,
  }) : _licenseGate = licenseGate ?? const LicenseGate(),
       _bookFactory = bookFactory ?? BookFactory(),
       _webBookExtractor = webBookExtractor ?? WebBookExtractor(),
       _ownsWebBookExtractor = webBookExtractor == null;

  final LibraryStore _libraryStore;
  final ProgressStore _progressStore;
  final CatalogRegistry _catalogRegistry;
  final LicenseGate _licenseGate;
  final BookFactory _bookFactory;
  final WebBookExtractor _webBookExtractor;
  final bool _ownsWebBookExtractor;
  final AiStructurer? _aiStructurer;

  List<BookSummary> _books = const [];
  Map<String, ReadingProgress> _progress = <String, ReadingProgress>{};
  bool _initialized = false;
  bool _isImporting = false;
  bool _isExporting = false;
  String? _importProgressLabel;
  double? _importProgress;
  String? _error;
  String? _statusMessage;
  bool _disposed = false;

  List<BookSummary> get books => List<BookSummary>.unmodifiable(_books);
  bool get isInitialized => _initialized;
  bool get isImporting => _isImporting;
  bool get isExporting => _isExporting;
  String? get importProgressLabel => _importProgressLabel;
  double? get importProgress => _importProgress;
  String? get error => _error;
  String? get statusMessage => _statusMessage;

  ReadingProgress? progressFor(String bookId) => _progress[bookId];

  BookSummary? summaryById(String bookId) {
    for (final book in _books) {
      if (book.id == bookId) {
        return book;
      }
    }
    return null;
  }

  /// Returns bookshelf entries filtered by [query] (title or author) and
  /// ordered by [sortOrder] for LibraryScreen list/grid views.
  List<BookSummary> sortedAndFilteredBooks({
    String query = '',
    LibrarySortOrder sortOrder = LibrarySortOrder.recent,
  }) {
    final trimmed = query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? List<BookSummary>.from(_books)
        : _books.where((b) {
            return b.title.toLowerCase().contains(trimmed) ||
                b.author.toLowerCase().contains(trimmed);
          }).toList();

    switch (sortOrder) {
      case LibrarySortOrder.recent:
        filtered.sort((a, b) {
          final aTime = a.lastOpenedAt ?? a.importedAt;
          final bTime = b.lastOpenedAt ?? b.importedAt;
          return bTime.compareTo(aTime);
        });
      case LibrarySortOrder.title:
        filtered.sort((a, b) => a.title.compareTo(b.title));
      case LibrarySortOrder.progress:
        filtered.sort((a, b) {
          final cmp = b.progress.compareTo(a.progress);
          if (cmp != 0) return cmp;
          return b.importedAt.compareTo(a.importedAt);
        });
      case LibrarySortOrder.added:
        filtered.sort((a, b) => b.importedAt.compareTo(a.importedAt));
    }
    return List<BookSummary>.unmodifiable(filtered);
  }

  Future<void> initialize() async {
    await _libraryStore.initialize();
    _books = await _libraryStore.loadSummaries();
    _progress = await _progressStore.load();
    _sortBooks();
    _initialized = true;
    _safeNotify();
  }

  void clearError() {
    if (_error != null) {
      _error = null;
      _safeNotify();
    }
  }

  void clearStatus() {
    if (_statusMessage != null) {
      _statusMessage = null;
      _safeNotify();
    }
  }

  void _setImportProgress(String? label, double? progress) {
    _importProgressLabel = label;
    _importProgress = progress?.clamp(0.0, 1.0);
    _safeNotify();
  }

  /// Imports a public-domain [CatalogBook] through deterministic [LicenseGate]
  /// BEFORE downloading any bytes, supports Wikisource / Internet Archive /
  /// Project Gutenberg, checks for duplicates, and persists to the
  /// backup-excluded catalog partition.
  Future<BookImportOutcome> importCatalogBook(
    CatalogBook candidate, {
    bool allowDuplicate = false,
    bool preferTraditional = true,
  }) async {
    if (_isImporting) {
      return const BookImportOutcome(errorMessage: '正在匯入其他書籍，請稍候。');
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _importProgressLabel = '正在驗證公版來源…';
    _importProgress = null;
    _safeNotify();

    try {
      // 1. Deterministic gate BEFORE any network download.
      final decision = _licenseGate.evaluateCatalogBook(candidate);
      if (!decision.canImportFullText) {
        _error = decision.reason;
        return BookImportOutcome(errorMessage: decision.reason);
      }

      if (!allowDuplicate) {
        final dup = LibraryStore.findDuplicate(
          _books,
          sourceKey: candidate.sourceKey,
        );
        if (dup != null) {
          return BookImportOutcome(duplicateOf: dup);
        }
      }

      final client = _catalogRegistry.byId(candidate.catalogId);
      if (client == null) {
        const msg = '找不到對應的公版書目錄客戶端。';
        _error = msg;
        return const BookImportOutcome(errorMessage: msg);
      }

      // 2. Fetch & parse according to catalog type.
      ParsedBook? parsed;
      BookSource bookSource = BookSource.gutenberg;

      if (client is WikisourceCatalogClient) {
        bookSource = BookSource.wikisource;
        _setImportProgress('正在從維基文庫組裝章節…', null);
        parsed = await client.fetchParsedBook(
          candidate,
          preferTraditional: preferTraditional,
          onProgress: (done, total) {
            final ratio = total > 0 ? done / total : null;
            _setImportProgress('正在整理維基文庫章節（$done/$total）…', ratio);
          },
        );
      } else {
        var epubUrl = candidate.epubUrl;
        var textUrl = candidate.textUrl;
        if (client is InternetArchiveCatalogClient) {
          bookSource = BookSource.internetArchive;
          if (epubUrl == null && textUrl == null) {
            _setImportProgress('正在查詢 Internet Archive 檔案清單…', null);
            final links = await client.resolveDownloadUrls(
              candidate.externalId,
            );
            epubUrl = links.epubUrl;
            textUrl = links.textUrl;
          }
        }

        Object? epubError;
        if (epubUrl != null) {
          try {
            _setImportProgress('正在下載 EPUB 公版書…', null);
            final bytes = await client.downloadBytes(epubUrl);
            _setImportProgress('正在解析 EPUB 章節…', 0.85);
            parsed = await parseEpubInIsolate(
              bytes,
              fallbackTitle: candidate.title,
              extractGutenbergNotice: candidate.catalogId == 'gutenberg',
            );
          } catch (err) {
            epubError = err;
          }
        }

        if (parsed == null && textUrl != null) {
          _setImportProgress('正在下載純文字公版書…', null);
          final bytes = await client.downloadBytes(textUrl);
          _setImportProgress('正在解析文字章節…', 0.85);
          parsed = await parseTextInIsolate(
            bytes,
            fallbackTitle: candidate.title,
            author: candidate.displayAuthor,
            language: candidate.languages.isEmpty
                ? (preferTraditional ? 'zh-Hant' : 'zh-Hans')
                : candidate.languages.first,
            preferTraditional: preferTraditional,
            extractGutenbergNotice: candidate.catalogId == 'gutenberg',
          );
        }

        if (parsed == null) {
          final msg = epubError != null
              ? '下載或解析公版書失敗：$epubError'
              : '此書籍目前沒有可供下載的 EPUB 或純文字格式。';
          _error = msg;
          return BookImportOutcome(errorMessage: msg);
        }
      }

      final normalizedParsed = ParsedBook(
        title: parsed.title.trim().isEmpty ? candidate.title : parsed.title,
        author: parsed.author == '佚名' && candidate.authors.isNotEmpty
            ? candidate.displayAuthor
            : parsed.author,
        language: candidate.languages.isEmpty
            ? parsed.language
            : candidate.languages.first,
        description: parsed.description.isEmpty
            ? candidate.description
            : parsed.description,
        chapters: parsed.chapters,
        licenseNotice: parsed.licenseNotice,
      );

      final book = _bookFactory.create(
        parsed: normalizedParsed,
        decision: decision,
        source: bookSource,
        sourceName: candidate.sourceName,
        sourceUrl: candidate.sourceUrl,
        sourceKey: candidate.sourceKey,
      );

      if (!allowDuplicate) {
        final contentDup = LibraryStore.findDuplicate(
          _books,
          contentHash: book.contentHash,
        );
        if (contentDup != null) {
          return BookImportOutcome(duplicateOf: contentDup);
        }
      }

      await _persistNewBook(book);
      _statusMessage = '已匯入《${book.title}》';
      return BookImportOutcome(importedBook: book);
    } on LicenseException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on CatalogException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on DrmProtectedException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on ArchiveSecurityException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on FormatException catch (e) {
      _error = '書籍格式解析失敗：${e.message}';
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = '匯入失敗：$e';
      return BookImportOutcome(errorMessage: _error);
    } finally {
      _isImporting = false;
      _importProgressLabel = null;
      _importProgress = null;
      _safeNotify();
    }
  }

  /// Imports a public HTTPS web reading resource through [LicenseGate] Class B
  /// rights attestation, extracts pure reading text (zero WebView), and
  /// optionally runs extractive AI ad-paragraph pruning when enabled in
  /// Settings and consented by the user.
  Future<BookImportOutcome> importPublicWebBook({
    required CatalogBook candidate,
    required bool attested,
    bool preferTraditional = true,
    SettingsController? settingsController,
    bool allowDuplicate = false,
  }) async {
    if (_isImporting) {
      return const BookImportOutcome(errorMessage: '正在匯入其他書籍，請稍候。');
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _importProgressLabel = '正在驗證網址與授權確認…';
    _importProgress = null;
    _safeNotify();

    try {
      // 1. Deterministic Class B gate BEFORE any network access.
      final decision = _licenseGate.evaluatePublicWebUrl(attested: attested);
      if (!decision.canImportFullText) {
        _error = decision.reason;
        return BookImportOutcome(errorMessage: decision.reason);
      }

      final targetUrl =
          candidate.epubUrl ??
          candidate.textUrl ??
          candidate.webUrl ??
          candidate.sourceUrl;
      if (targetUrl.trim().isEmpty) {
        const msg = '此項目缺少有效的公開 HTTPS 網址。';
        _error = msg;
        return const BookImportOutcome(errorMessage: msg);
      }

      if (!allowDuplicate) {
        final dup = LibraryStore.findDuplicate(
          _books,
          sourceKey: candidate.sourceKey,
        );
        if (dup != null) {
          return BookImportOutcome(duplicateOf: dup);
        }
      }

      final attestedAt = DateTime.now().toUtc();
      var parsed = await _webBookExtractor.extractFromUrl(
        targetUrl,
        fallbackTitle: candidate.title,
        fallbackAuthor: candidate.authors.isEmpty
            ? null
            : candidate.displayAuthor,
        preferTraditional: preferTraditional,
        onProgress: (done, total, stage) {
          final ratio = total > 0 ? done / total : null;
          final label = switch (stage) {
            'chapter' => '正在提取純文字章節（$done/$total）…',
            'parse' => '正在排版整理章節…',
            _ => '正在擷取公開網頁內容…',
          };
          _setImportProgress(label, ratio);
        },
      );

      // 2. Optional extractive AI deep ad cleaning (OFF by default, consent-gated).
      parsed = await _maybeRunExtractiveAiCleaning(
        parsed: parsed,
        settingsController: settingsController,
      );

      final book = _bookFactory.create(
        parsed: parsed,
        decision: decision,
        source: BookSource.webImport,
        sourceName: candidate.sourceName.isEmpty
            ? '公開網頁匯入'
            : candidate.sourceName,
        sourceUrl: targetUrl,
        sourceKey: candidate.sourceKey,
        attestedAt: attestedAt,
      );

      if (!allowDuplicate) {
        final contentDup = LibraryStore.findDuplicate(
          _books,
          contentHash: book.contentHash,
        );
        if (contentDup != null) {
          return BookImportOutcome(duplicateOf: contentDup);
        }
      }

      await _persistNewBook(book);
      _statusMessage = '已匯入《${book.title}》';
      return BookImportOutcome(importedBook: book);
    } on LicenseException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on WebAccessRestrictedException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on WebBookExtractionException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on DrmProtectedException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on ArchiveSecurityException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on FormatException catch (e) {
      _error = '網頁內容解析失敗：${e.message}';
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = '匯入公開網頁失敗：$e';
      return BookImportOutcome(errorMessage: _error);
    } finally {
      _isImporting = false;
      _importProgressLabel = null;
      _importProgress = null;
      _safeNotify();
    }
  }

  Future<ParsedBook> _maybeRunExtractiveAiCleaning({
    required ParsedBook parsed,
    required SettingsController? settingsController,
  }) async {
    if (settingsController == null || _aiStructurer == null) {
      return parsed;
    }
    final settings = settingsController.settings;
    if (!settings.aiDeepCleaningEnabled ||
        !settings.aiEnabled ||
        !settingsController.hasApiKey) {
      return parsed;
    }

    final apiKey = await settingsController.readApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      return parsed;
    }

    // Only run AI cleaning when user already consented to this host.
    Uri baseUri;
    try {
      baseUri = validateRemoteAiBaseUrl(settings.aiBaseUrl);
    } on AiException {
      return parsed;
    }
    if (settings.aiConsentedHost?.trim().toLowerCase() !=
        baseUri.host.toLowerCase()) {
      return parsed;
    }

    const maxChaptersToClean = 20;
    final cleanCount = parsed.chapters.length < maxChaptersToClean
        ? parsed.chapters.length
        : maxChaptersToClean;

    final updatedChapters = List<Chapter>.from(parsed.chapters);
    for (var i = 0; i < cleanCount; i++) {
      _setImportProgress(
        '正在執行深度 AI 去廣告清洗（${i + 1}/$cleanCount）…',
        (i + 1) / cleanCount,
      );
      final chapter = updatedChapters[i];
      final paragraphs = WebBookCleaning.splitParagraphs(chapter.content);
      if (paragraphs.length < 3) {
        continue;
      }
      try {
        final dropIndices = await _aiStructurer.identifyAdParagraphIndices(
          baseUrl: settings.aiBaseUrl,
          apiKey: apiKey,
          model: settings.aiModel,
          consentedHost: settings.aiConsentedHost,
          paragraphs: paragraphs,
        );
        if (dropIndices.isNotEmpty) {
          final cleanedContent = WebBookCleaning.applyExtractiveDropIndices(
            paragraphs,
            dropIndices,
          );
          updatedChapters[i] = Chapter(
            id: chapter.id,
            title: chapter.title,
            originalTitle: chapter.originalTitle,
            content: cleanedContent,
          );
        }
      } catch (_) {
        // Never abort book import if an optional AI cleaning pass fails.
        break;
      }
    }

    return ParsedBook(
      title: parsed.title,
      author: parsed.author,
      language: parsed.language,
      description: parsed.description,
      chapters: updatedChapters,
      licenseNotice: parsed.licenseNotice,
    );
  }

  /// Imports a user-provided local `.epub`, `.txt`, or `.wbook.zip` file.
  ///
  /// Enforces user attestation BEFORE parsing any bytes.
  Future<BookImportOutcome> importLocalBytes({
    required Uint8List bytes,
    required String fileName,
    required bool attested,
    bool preferTraditional = true,
    bool allowDuplicate = false,
  }) async {
    if (_isImporting) {
      return const BookImportOutcome(errorMessage: '正在匯入其他書籍，請稍候。');
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    notifyListeners();

    try {
      final lower = fileName.toLowerCase().trim();
      final isBookPack = lower.endsWith('.wbook.zip') || lower.endsWith('.zip');
      final isEpub = lower.endsWith('.epub');
      final isTxt = lower.endsWith('.txt');

      if (!isBookPack && !isEpub && !isTxt) {
        const msg = '僅支援 .epub、.txt 與 .wbook.zip（BookPack）檔案。';
        _error = msg;
        return const BookImportOutcome(errorMessage: msg);
      }

      // 1. Deterministic gate BEFORE reading/parsing any full-text bytes.
      final decision = isBookPack
          ? _licenseGate.evaluateBookPack(attested: attested)
          : _licenseGate.evaluateLocalFile(attested: attested);
      if (!decision.canImportFullText) {
        _error = decision.reason;
        return BookImportOutcome(errorMessage: decision.reason);
      }

      final attestedAt = DateTime.now().toUtc();
      final fallbackTitle = _stripKnownExtensions(fileName);

      ParsedBook parsed;
      BookSource source;
      var integrityWarning = false;

      if (isBookPack) {
        final packResult = await BookPackService.importInIsolate(bytes);
        parsed = packResult.parsedBook;
        source = BookSource.bookPack;
        integrityWarning = !packResult.integrityVerified;
      } else if (isEpub) {
        parsed = await parseEpubInIsolate(bytes, fallbackTitle: fallbackTitle);
        source = BookSource.localEpub;
      } else {
        parsed = await parseTextInIsolate(
          bytes,
          fallbackTitle: fallbackTitle,
          preferTraditional: preferTraditional,
        );
        source = BookSource.localTxt;
      }

      final book = _bookFactory.create(
        parsed: parsed,
        decision: decision,
        source: source,
        sourceName: isBookPack ? 'BookPack 匯入' : '本地檔案',
        attestedAt: attestedAt,
      );

      if (!allowDuplicate) {
        final dup = LibraryStore.findDuplicate(
          _books,
          contentHash: book.contentHash,
        );
        if (dup != null) {
          return BookImportOutcome(
            duplicateOf: dup,
            bookPackIntegrityWarning: integrityWarning,
          );
        }
      }

      await _persistNewBook(book);
      _statusMessage = integrityWarning
          ? '已匯入《${book.title}》（提醒：BookPack 雜湊驗證不符，內容可能曾被修改）'
          : '已匯入《${book.title}》';
      return BookImportOutcome(
        importedBook: book,
        bookPackIntegrityWarning: integrityWarning,
      );
    } on LicenseException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on DrmProtectedException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on ArchiveSecurityException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on FormatException catch (e) {
      _error = '檔案解析失敗：${e.message}';
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = '匯入本地檔案失敗：$e';
      return BookImportOutcome(errorMessage: _error);
    } finally {
      _isImporting = false;
      notifyListeners();
    }
  }

  /// Loads full book data from local storage.
  Future<Book?> loadFullBook(String bookId) async {
    final summary = summaryById(bookId);
    return _libraryStore.loadBook(bookId, licenseHint: summary?.license);
  }

  /// Persists an updated [Book] (e.g. after AI chapter title rename/restore or
  /// audiobook cast update) and syncs its library summary.
  Future<void> saveUpdatedBook(Book book) async {
    await _libraryStore.saveBook(book);
    final currentProgress = _progress[book.id]?.percent ?? 0.0;
    final nextSummary = book.toSummary(progress: currentProgress);
    final nextList = <BookSummary>[
      for (final item in _books) item.id == book.id ? nextSummary : item,
    ];
    _books = nextList;
    _sortBooks();
    await _libraryStore.saveSummaries(_books);
    notifyListeners();
  }

  /// Updates cached reading progress & summary progress percentage in memory
  /// (actual disk persistence of `progress.json` is coordinated via
  /// [persistProgressMap]).
  void syncProgressSnapshot(ReadingProgress progress) {
    if (_disposed) {
      return;
    }
    _progress = Map<String, ReadingProgress>.from(_progress)
      ..[progress.bookId] = progress;
    final updated = <BookSummary>[];
    var changed = false;
    for (final item in _books) {
      if (item.id == progress.bookId) {
        updated.add(
          item.copyWith(
            progress: progress.percent,
            lastOpenedAt: progress.updatedAt,
          ),
        );
        changed = true;
      } else {
        updated.add(item);
      }
    }
    if (changed) {
      _books = updated;
      _sortBooks();
      notifyListeners();
    }
  }

  Future<void> persistProgressMap() async {
    if (_disposed) {
      return;
    }
    await _progressStore.save(_progress);
    await _libraryStore.saveSummaries(_books);
  }

  /// Exports [bookId] into `Caches/shutianxia/packs/<id>.wbook.zip` in a
  /// background Isolate for system share sheet transfer.
  Future<File?> exportBookPack(
    String bookId, {
    BookPackGutenbergMode gutenbergMode =
        BookPackGutenbergMode.includeLicenseNotice,
  }) async {
    if (_isExporting) {
      return null;
    }
    _isExporting = true;
    _error = null;
    notifyListeners();

    try {
      final book = await loadFullBook(bookId);
      if (book == null) {
        _error = '找不到本地書籍檔案，無法匯出 BookPack。';
        return null;
      }
      final exported = await BookPackService.exportToCacheFile(
        book: book,
        paths: _libraryStore.paths,
        gutenbergMode: gutenbergMode,
      );
      _statusMessage = '已產生 BookPack：${book.title}';
      return exported;
    } catch (e) {
      _error = '匯出 BookPack 失敗：$e';
      return null;
    } finally {
      _isExporting = false;
      if (!_disposed) {
        notifyListeners();
      }
    }
  }

  /// Deletes book JSON, pack cache, audio cache, summary entry, and progress.
  Future<void> deleteBook(String bookId) async {
    _error = null;
    await _libraryStore.deleteBookFiles(bookId);
    _books = _books.where((b) => b.id != bookId).toList();
    _progress = Map<String, ReadingProgress>.from(_progress)..remove(bookId);
    await _libraryStore.saveSummaries(_books);
    await _progressStore.save(_progress);
    _statusMessage = '已從書架移除書籍與本地檔案。';
    if (!_disposed) {
      notifyListeners();
    }
  }

  Future<void> _persistNewBook(Book book) async {
    await _libraryStore.saveBook(book);
    final next = <BookSummary>[book.toSummary(), ..._books];
    await _libraryStore.saveSummaries(next);
    _books = next;
    _sortBooks();
  }

  void _sortBooks() {
    final sorted = List<BookSummary>.from(_books);
    sorted.sort((a, b) {
      final aTime = a.lastOpenedAt ?? a.importedAt;
      final bTime = b.lastOpenedAt ?? b.importedAt;
      return bTime.compareTo(aTime);
    });
    _books = sorted;
  }

  static String _stripKnownExtensions(String fileName) {
    final base = fileName.split(RegExp(r'[/\\]')).last;
    final lower = base.toLowerCase();
    for (final suffix in const ['.wbook.zip', '.epub', '.txt', '.zip']) {
      if (lower.endsWith(suffix)) {
        return base.substring(0, base.length - suffix.length);
      }
    }
    return base;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (_ownsWebBookExtractor) {
      _webBookExtractor.close();
    }
    super.dispose();
  }
}
