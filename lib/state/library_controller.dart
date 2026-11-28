import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';

import '../data/bookpack/bookpack_service.dart';
import '../data/booksource/book_source_client.dart';
import '../data/local/library_store.dart';
import '../data/local/progress_store.dart';
import '../data/parsers/epub_parser.dart';
import '../data/parsers/safe_zip_reader.dart';
import '../data/parsers/text_file_parser.dart';
import '../data/remote/ai_client.dart';
import '../data/remote/catalog_registry.dart';
import '../data/remote/gutendex_client.dart';
import '../data/remote/internet_archive_client.dart';
import '../data/remote/web_book_extractor.dart';
import '../data/remote/wikisource_client.dart';
import '../domain/booksource/book_source_model.dart';
import '../domain/models/app_settings.dart';
import '../domain/models/book.dart';
import '../domain/models/catalog_book.dart';
import '../domain/models/catalog_book_preview.dart';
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
/// catalog/local/web/book-source/BookPack imports, exports, and book deletions.
class LibraryController extends ChangeNotifier {
  LibraryController({
    required this._libraryStore,
    required this._progressStore,
    required this._catalogRegistry,
    LicenseGate? licenseGate,
    BookFactory? bookFactory,
    WebBookExtractor? webBookExtractor,
    this._bookSourceClient,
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
  final BookSourceClient? _bookSourceClient;
  final AiStructurer? _aiStructurer;

  List<BookSummary> _books = const [];
  Map<String, ReadingProgress> _progress = <String, ReadingProgress>{};
  Book? _hotBook;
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
  /// ordered by [sortOrder] for LibraryScreen list/grid views. Books whose IDs
  /// appear in [pinnedBookIds] always float to the top while preserving the
  /// active [sortOrder] within pinned and unpinned groups.
  List<BookSummary> sortedAndFilteredBooks({
    String query = '',
    LibrarySortOrder sortOrder = LibrarySortOrder.recent,
    Set<String> pinnedBookIds = const <String>{},
  }) {
    final trimmed = query.trim().toLowerCase();
    final filtered = trimmed.isEmpty
        ? List<BookSummary>.from(_books)
        : _books.where((b) {
            return b.title.toLowerCase().contains(trimmed) ||
                b.author.toLowerCase().contains(trimmed);
          }).toList();

    int compareByOrder(BookSummary a, BookSummary b) {
      return switch (sortOrder) {
        LibrarySortOrder.recent => (b.lastOpenedAt ?? b.importedAt).compareTo(
          a.lastOpenedAt ?? a.importedAt,
        ),
        LibrarySortOrder.title => a.title.compareTo(b.title),
        LibrarySortOrder.progress => () {
          final cmp = b.progress.compareTo(a.progress);
          return cmp != 0 ? cmp : b.importedAt.compareTo(a.importedAt);
        }(),
        LibrarySortOrder.added => b.importedAt.compareTo(a.importedAt),
      };
    }

    filtered.sort((a, b) {
      if (pinnedBookIds.isNotEmpty) {
        final aPinned = pinnedBookIds.contains(a.id);
        final bPinned = pinnedBookIds.contains(b.id);
        if (aPinned != bPinned) {
          return aPinned ? -1 : 1;
        }
      }
      return compareByOrder(a, b);
    });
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

  static String _t(bool preferTraditional, String hant, String hans) =>
      preferTraditional ? hant : hans;

  static String _formatCatalogError(
    CatalogException error, {
    required String catalogId,
    required bool preferTraditional,
  }) {
    final code = error.statusCode;
    if (code == 503 || code == 502 || code == 504 || code == 429) {
      if (catalogId == 'gutenberg') {
        return _t(
          preferTraditional,
          'Project Gutenberg 伺服器暫時忙碌（HTTP $code），已自動嘗試官方備用節點與純文字版本仍無法下載。請稍後再試，或改選維基文庫／Internet Archive，或匯入本地檔案。',
          'Project Gutenberg 服务器暂时繁忙（HTTP $code），已自动尝试官方备用节点与纯文本版本仍无法下载。请稍后再试，或改选维基文库／Internet Archive，或导入本地文件。',
        );
      }
      return _t(
        preferTraditional,
        '公版書伺服器暫時忙碌（HTTP $code），請稍後重試或改選其他來源。',
        '公版书服务器暂时繁忙（HTTP $code），请稍后重试或改选其他来源。',
      );
    }
    if (code != null) {
      return _t(preferTraditional, '下載書籍失敗（HTTP $code）', '下载书籍失败（HTTP $code）');
    }
    if (preferTraditional) {
      return error.message;
    }
    if (error.message.contains('逾時')) {
      return '下载书籍超时，请稍后重试或改选其他来源。';
    }
    if (error.message.contains('安全上限')) {
      return '远程书籍文件大小超过安全上限（200 MB），已中止下载。';
    }
    if (error.message.contains('HTTPS')) {
      return '基于安全规范，目录请求仅允许 HTTPS 连接。';
    }
    return '下载书籍失败，请检查网络或改选其他来源后重试。';
  }

  /// Fetches rich pre-import metadata and the full chapter title directory for
  /// a search result [candidate] so readers can verify edition & chapter list
  /// before importing.
  Future<CatalogBookPreview> fetchCandidatePreview({
    required CatalogBook candidate,
    LegadoBookSource? bookSource,
    bool preferTraditional = true,
  }) async {
    if (candidate.isBookSource) {
      final client = _bookSourceClient;
      if (client == null || bookSource == null) {
        throw BookSourceException(
          _t(
            preferTraditional,
            '找不到對應的書源設定，無法讀取書籍詳情與目錄。',
            '找不到对应的书源配置，无法读取书籍详情与目录。',
          ),
        );
      }
      final bookUrl = (candidate.webUrl ?? candidate.externalId).trim();
      return client.fetchBookPreview(
        source: bookSource,
        bookUrl: bookUrl,
        fallbackTitle: candidate.title,
        fallbackAuthor: candidate.authors.isEmpty
            ? null
            : candidate.displayAuthor,
        fallbackDescription: candidate.description,
        preferTraditional: preferTraditional,
      );
    }

    if (candidate.catalogId == 'wikisource') {
      final client = _catalogRegistry.byId(candidate.catalogId);
      if (client is WikisourceCatalogClient) {
        return client.fetchBookPreview(
          candidate,
          preferTraditional: preferTraditional,
        );
      }
    }

    if (candidate.isWebDiscovery) {
      final url = (candidate.webUrl ?? candidate.sourceUrl).trim();
      return _webBookExtractor.fetchPreview(
        url,
        fallbackTitle: candidate.title,
        fallbackAuthor: candidate.authors.isEmpty
            ? null
            : candidate.displayAuthor,
        fallbackDescription: candidate.description,
        sourceName: candidate.sourceName,
        preferTraditional: preferTraditional,
      );
    }

    // Public-domain archive catalogs (Project Gutenberg, Internet Archive, etc.).
    var epubUrl = candidate.epubUrl;
    var textUrl = candidate.textUrl;
    final client = _catalogRegistry.byId(candidate.catalogId);
    if (client is InternetArchiveCatalogClient &&
        epubUrl == null &&
        textUrl == null) {
      try {
        final resolved = await client.resolveDownloadUrls(candidate.externalId);
        epubUrl = resolved.epubUrl;
        textUrl = resolved.textUrl;
      } catch (_) {
        // Non-fatal: keep known search metadata.
      }
    }

    final formats = <String>[
      if (epubUrl != null) 'EPUB',
      if (textUrl != null) _t(preferTraditional, '純文字 TXT', '纯文本 TXT'),
      if (epubUrl == null && textUrl == null && candidate.webUrl != null)
        _t(preferTraditional, '公開頁面', '公开页面'),
    ];
    final formatsSummary = formats.isEmpty
        ? _t(preferTraditional, '公版典藏檔', '公版典藏文件')
        : formats.join(' / ');

    return CatalogBookPreview(
      title: candidate.title,
      author: candidate.displayAuthor,
      sourceName: candidate.sourceName,
      sourceUrl: candidate.sourceUrl.isNotEmpty
          ? candidate.sourceUrl
          : (candidate.webUrl ?? ''),
      description: candidate.description.trim(),
      languages: candidate.languages,
      formatsSummary: formatsSummary,
      note: _t(
        preferTraditional,
        '此書來源為公版電子書壓縮檔（$formatsSummary），匯入後本機解析器會自動拆解並顯示完整章節目錄。',
        '此书来源为公版电子书归档（$formatsSummary），导入后本地解析器会自动拆解并显示完整章节目录。',
      ),
    );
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
      return BookImportOutcome(
        errorMessage: _t(preferTraditional, '正在匯入其他書籍，請稍候。', '正在导入其他书籍，请稍候。'),
      );
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _importProgressLabel = _t(preferTraditional, '正在驗證公版來源…', '正在验证公版来源…');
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
        final msg = _t(preferTraditional, '找不到對應的公版書目錄客戶端。', '找不到对应的公版书目录客户端。');
        _error = msg;
        return BookImportOutcome(errorMessage: msg);
      }

      // 2. Fetch & parse according to catalog type.
      ParsedBook? parsed;
      BookSource bookSource = BookSource.gutenberg;

      if (client is WikisourceCatalogClient) {
        bookSource = BookSource.wikisource;
        _setImportProgress(
          _t(preferTraditional, '正在從維基文庫組裝章節…', '正在从维基文库组装章节…'),
          null,
        );
        parsed = await client.fetchParsedBook(
          candidate,
          preferTraditional: preferTraditional,
          onProgress: (done, total) {
            final ratio = total > 0 ? done / total : null;
            _setImportProgress(
              _t(
                preferTraditional,
                '正在整理維基文庫章節（$done/$total）…',
                '正在整理维基文库章节（$done/$total）…',
              ),
              ratio,
            );
          },
        );
      } else if (client is GutendexClient) {
        bookSource = BookSource.gutenberg;
        final failedHosts = <String>{};
        final epubCandidates = GutendexClient.candidateEpubUrlsFor(candidate);
        final textCandidates = GutendexClient.candidateTextUrlsFor(candidate);
        CatalogException? catalogError;
        Object? parseError;

        if (epubCandidates.isNotEmpty) {
          try {
            _setImportProgress(
              _t(preferTraditional, '正在下載 EPUB 公版書…', '正在下载 EPUB 公版书…'),
              null,
            );
            final downloaded = await client.downloadFirstAvailable(
              epubCandidates,
              failedHosts: failedHosts,
              onAttempt: (index, _, uri) {
                if (index > 0) {
                  _setImportProgress(
                    _t(
                      preferTraditional,
                      '主節點忙碌，正在切換官方備用節點（${uri.host}）…',
                      '主节点繁忙，正在切换官方备用节点（${uri.host}）…',
                    ),
                    null,
                  );
                }
              },
            );
            _setImportProgress(
              _t(preferTraditional, '正在解析 EPUB 章節…', '正在解析 EPUB 章节…'),
              0.85,
            );
            parsed = await parseEpubInIsolate(
              downloaded.bytes,
              fallbackTitle: candidate.title,
              extractGutenbergNotice: true,
            );
          } on DrmProtectedException {
            rethrow;
          } on ArchiveSecurityException {
            rethrow;
          } on CatalogException catch (err) {
            catalogError = err;
          } catch (err) {
            parseError = err;
          }
        }

        if (parsed == null && textCandidates.isNotEmpty) {
          try {
            _setImportProgress(
              _t(preferTraditional, '正在改試純文字公版書版本…', '正在改试纯文本公版书版本…'),
              null,
            );
            final downloaded = await client.downloadFirstAvailable(
              textCandidates,
              failedHosts: failedHosts,
              onAttempt: (index, _, uri) {
                if (index > 0) {
                  _setImportProgress(
                    _t(
                      preferTraditional,
                      '正在從官方備用節點取得純文字（${uri.host}）…',
                      '正在从官方备用节点获取纯文本（${uri.host}）…',
                    ),
                    null,
                  );
                }
              },
            );
            _setImportProgress(
              _t(preferTraditional, '正在解析文字章節…', '正在解析文字章节…'),
              0.85,
            );
            parsed = await parseTextInIsolate(
              downloaded.bytes,
              fallbackTitle: candidate.title,
              author: candidate.displayAuthor,
              language: candidate.languages.isEmpty
                  ? (preferTraditional ? 'zh-Hant' : 'zh-Hans')
                  : candidate.languages.first,
              preferTraditional: preferTraditional,
              extractGutenbergNotice: true,
            );
          } on DrmProtectedException {
            rethrow;
          } on ArchiveSecurityException {
            rethrow;
          } on CatalogException catch (err) {
            // Preserve the primary HTTP 503/504 error over a secondary 404.
            if (catalogError == null ||
                (err.statusCode != null &&
                    err.statusCode != 404 &&
                    (catalogError.statusCode == null ||
                        catalogError.statusCode == 404))) {
              catalogError = err;
            }
          } catch (err) {
            parseError ??= err;
          }
        }

        if (parsed == null) {
          if (catalogError != null) {
            throw catalogError;
          }
          final msg = parseError != null
              ? _t(
                  preferTraditional,
                  '下載或解析公版書失敗：$parseError',
                  '下载或解析公版书失败：$parseError',
                )
              : _t(
                  preferTraditional,
                  '此書籍目前沒有可供下載的 EPUB 或純文字格式。',
                  '此书籍目前没有可供下载的 EPUB 或纯文本格式。',
                );
          _error = msg;
          return BookImportOutcome(errorMessage: msg);
        }
      } else {
        var epubUrl = candidate.epubUrl;
        var textUrl = candidate.textUrl;
        if (client is InternetArchiveCatalogClient) {
          bookSource = BookSource.internetArchive;
          if (epubUrl == null && textUrl == null) {
            _setImportProgress(
              _t(
                preferTraditional,
                '正在查詢 Internet Archive 檔案清單…',
                '正在查询 Internet Archive 文件列表…',
              ),
              null,
            );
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
            _setImportProgress(
              _t(preferTraditional, '正在下載 EPUB 公版書…', '正在下载 EPUB 公版书…'),
              null,
            );
            final bytes = await client.downloadBytes(epubUrl);
            _setImportProgress(
              _t(preferTraditional, '正在解析 EPUB 章節…', '正在解析 EPUB 章节…'),
              0.85,
            );
            parsed = await parseEpubInIsolate(
              bytes,
              fallbackTitle: candidate.title,
              extractGutenbergNotice: candidate.catalogId == 'gutenberg',
            );
          } on DrmProtectedException {
            rethrow;
          } on ArchiveSecurityException {
            rethrow;
          } catch (err) {
            epubError = err;
          }
        }

        if (parsed == null && textUrl != null) {
          try {
            _setImportProgress(
              _t(preferTraditional, '正在下載純文字公版書…', '正在下载纯文本公版书…'),
              null,
            );
            final bytes = await client.downloadBytes(textUrl);
            _setImportProgress(
              _t(preferTraditional, '正在解析文字章節…', '正在解析文字章节…'),
              0.85,
            );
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
          } on DrmProtectedException {
            rethrow;
          } on ArchiveSecurityException {
            rethrow;
          } catch (err) {
            if (err is CatalogException) {
              rethrow;
            }
            epubError ??= err;
          }
        }

        if (parsed == null) {
          if (epubError is CatalogException) {
            throw epubError;
          }
          final msg = epubError != null
              ? _t(
                  preferTraditional,
                  '下載或解析公版書失敗：$epubError',
                  '下载或解析公版书失败：$epubError',
                )
              : _t(
                  preferTraditional,
                  '此書籍目前沒有可供下載的 EPUB 或純文字格式。',
                  '此书籍目前没有可供下载的 EPUB 或纯文本格式。',
                );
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
      _statusMessage = _t(
        preferTraditional,
        '已匯入《${book.title}》',
        '已导入《${book.title}》',
      );
      return BookImportOutcome(importedBook: book);
    } on LicenseException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on CatalogException catch (e) {
      final formatted = _formatCatalogError(
        e,
        catalogId: candidate.catalogId,
        preferTraditional: preferTraditional,
      );
      _error = formatted;
      return BookImportOutcome(errorMessage: formatted);
    } on DrmProtectedException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on ArchiveSecurityException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } on FormatException catch (e) {
      _error = _t(
        preferTraditional,
        '書籍格式解析失敗：${e.message}',
        '书籍格式解析失败：${e.message}',
      );
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = _t(preferTraditional, '匯入失敗：$e', '导入失败：$e');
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
      return BookImportOutcome(
        errorMessage: _t(preferTraditional, '正在匯入其他書籍，請稍候。', '正在导入其他书籍，请稍候。'),
      );
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _importProgressLabel = _t(
      preferTraditional,
      '正在驗證網址與授權確認…',
      '正在验证网址与授权确认…',
    );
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
        final msg = _t(
          preferTraditional,
          '此項目缺少有效的公開 HTTPS 網址。',
          '此项目缺少有效的公开 HTTPS 网址。',
        );
        _error = msg;
        return BookImportOutcome(errorMessage: msg);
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
            'chapter' => _t(
              preferTraditional,
              '正在提取純文字章節（$done/$total）…',
              '正在提取纯文本章节（$done/$total）…',
            ),
            'parse' => _t(preferTraditional, '正在排版整理章節…', '正在排版整理章节…'),
            _ => _t(preferTraditional, '正在擷取公開網頁內容…', '正在抓取公开网页内容…'),
          };
          _setImportProgress(label, ratio);
        },
      );

      // 2. Optional extractive AI deep ad cleaning (OFF by default, consent-gated).
      parsed = await _maybeRunExtractiveAiCleaning(
        parsed: parsed,
        settingsController: settingsController,
        preferTraditional: preferTraditional,
      );

      final chapters = parsed.chapters;
      _setImportProgress(
        _t(
          preferTraditional,
          '正在建立目錄索引與寫入書庫（共 ${chapters.length} 章）…',
          '正在建立目录索引与写入书库（共 ${chapters.length} 章）…',
        ),
        0.95,
      );
      final metrics = await _computeBookMetrics(chapters);

      final book = _bookFactory.create(
        parsed: parsed,
        decision: decision,
        source: BookSource.webImport,
        sourceName: candidate.sourceName.isEmpty
            ? _t(preferTraditional, '公開網頁匯入', '公开网页导入')
            : candidate.sourceName,
        sourceUrl: targetUrl,
        sourceKey: candidate.sourceKey,
        attestedAt: attestedAt,
        precomputedContentHash: metrics.hash,
        precomputedWordCount: metrics.words,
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
      _statusMessage = _t(
        preferTraditional,
        '已匯入《${book.title}》',
        '已导入《${book.title}》',
      );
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
      _error = _t(
        preferTraditional,
        '網頁內容解析失敗：${e.message}',
        '网页内容解析失败：${e.message}',
      );
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = _t(preferTraditional, '匯入公開網頁失敗：$e', '导入公开网页失败：$e');
      return BookImportOutcome(errorMessage: _error);
    } finally {
      _isImporting = false;
      _importProgressLabel = null;
      _importProgress = null;
      _safeNotify();
    }
  }

  /// Imports a book discovered via a built-in Legado (`shuyuan`) book source,
  /// fetching its TOC and chapters into a local offline [Book] (zero WebView).
  Future<BookImportOutcome> importBookSourceBook({
    required CatalogBook candidate,
    required LegadoBookSource source,
    bool preferTraditional = true,
    SettingsController? settingsController,
    bool allowDuplicate = false,
  }) async {
    if (_isImporting) {
      return BookImportOutcome(
        errorMessage: _t(preferTraditional, '正在匯入其他書籍，請稍候。', '正在导入其他书籍，请稍候。'),
      );
    }

    final client = _bookSourceClient;
    if (client == null) {
      final msg = _t(preferTraditional, '書源客戶端尚未初始化。', '书源客户端尚未初始化。');
      _error = msg;
      _safeNotify();
      return BookImportOutcome(errorMessage: msg);
    }

    final targetUrl = candidate.webUrl ?? candidate.sourceUrl;
    if (targetUrl.trim().isEmpty) {
      final msg = _t(preferTraditional, '書源項目缺少書籍連結。', '书源项目缺少书籍链接。');
      _error = msg;
      _safeNotify();
      return BookImportOutcome(errorMessage: msg);
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _importProgressLabel = _t(
      preferTraditional,
      '正在從書源（${source.name}）載入目錄…',
      '正在从书源（${source.name}）加载目录…',
    );
    _importProgress = null;
    _safeNotify();

    try {
      if (!allowDuplicate) {
        final dup = LibraryStore.findDuplicate(
          _books,
          sourceKey: candidate.sourceKey,
        );
        if (dup != null) {
          return BookImportOutcome(duplicateOf: dup);
        }
      }

      var parsed = await client.fetchBook(
        source: source,
        bookUrl: targetUrl,
        fallbackTitle: candidate.title,
        fallbackAuthor: candidate.authors.isEmpty
            ? null
            : candidate.displayAuthor,
        fallbackDescription: candidate.description,
        preferTraditional: preferTraditional,
        onProgress: (done, total, stage) {
          final ratio = total > 0 ? (done / total) * 0.92 : null;
          final label = switch (stage) {
            'chapter' => _t(
              preferTraditional,
              '正在從「${source.name}」擷取章節（$done/$total）…',
              '正在从“${source.name}”抓取章节（$done/$total）…',
            ),
            'toc' =>
              done > 0
                  ? _t(
                      preferTraditional,
                      '正在解析「${source.name}」章節目錄（已發現 $done 章）…',
                      '正在解析“${source.name}”章节目录（已发现 $done 章）…',
                    )
                  : _t(
                      preferTraditional,
                      '正在解析「${source.name}」章節目錄…',
                      '正在解析“${source.name}”章节目录…',
                    ),
            _ => _t(
              preferTraditional,
              '正在連線書源「${source.name}」…',
              '正在连接书源“${source.name}”…',
            ),
          };
          _setImportProgress(label, ratio);
        },
      );

      // Optional extractive AI ad cleaning when user enabled it in Settings.
      parsed = await _maybeRunExtractiveAiCleaning(
        parsed: parsed,
        settingsController: settingsController,
        preferTraditional: preferTraditional,
      );

      final chapters = parsed.chapters;
      _setImportProgress(
        _t(
          preferTraditional,
          '正在建立目錄索引與寫入書庫（共 ${chapters.length} 章）…',
          '正在建立目录索引与写入书库（共 ${chapters.length} 章）…',
        ),
        0.95,
      );
      final metrics = await _computeBookMetrics(chapters);

      final decision = _licenseGate.evaluatePublicWebUrl(attested: true);
      final book = _bookFactory.create(
        parsed: parsed,
        decision: decision,
        source: BookSource.bookSource,
        sourceName: source.name,
        sourceUrl: targetUrl,
        sourceKey: candidate.sourceKey,
        attestedAt: DateTime.now().toUtc(),
        precomputedContentHash: metrics.hash,
        precomputedWordCount: metrics.words,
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
      _statusMessage = _t(
        preferTraditional,
        '已從書源匯入《${book.title}》（共 ${book.chapters.length} 章）',
        '已从书源导入《${book.title}》（共 ${book.chapters.length} 章）',
      );
      return BookImportOutcome(importedBook: book);
    } on BookSourceException catch (e) {
      _error = e.message;
      return BookImportOutcome(errorMessage: e.message);
    } catch (e) {
      _error = _t(preferTraditional, '書源匯入失敗：$e', '书源导入失败：$e');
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
    required bool preferTraditional,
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
        _t(
          preferTraditional,
          '正在執行深度 AI 去廣告清洗（${i + 1}/$cleanCount）…',
          '正在执行深度 AI 去广告清洗（${i + 1}/$cleanCount）…',
        ),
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

  /// Streams and imports a user-provided local `.epub`, `.txt`, or `.wbook.zip`
  /// file with smooth staged progress (`0%` → `100%`), background Isolate
  /// parsing/hashing/persistence, and post-write content verification.
  Future<BookImportOutcome> importLocalByteStream({
    required Stream<List<int>> byteStream,
    required String fileName,
    int? knownLength,
    required bool attested,
    bool preferTraditional = true,
    bool allowDuplicate = false,
  }) async {
    if (_isImporting) {
      return BookImportOutcome(
        errorMessage: _t(preferTraditional, '正在匯入其他書籍，請稍候。', '正在导入其他书籍，请稍候。'),
      );
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _setImportProgress(_t(preferTraditional, '正在讀取本地檔案…', '正在读取本地文件…'), 0.03);

    try {
      final builder = BytesBuilder(copy: false);
      var totalRead = 0;
      var lastReportedBytes = 0;
      const reportStepBytes = 1024 * 1024; // update UI every ~1 MB

      await for (final chunk in byteStream) {
        totalRead += chunk.length;
        if (totalRead > maxPlainTextImportBytes) {
          final msg = _t(
            preferTraditional,
            '所選檔案超過 200 MB 安全上限，已中止載入以保護裝置記憶體。',
            '所选文件超过 200 MB 安全上限，已中止加载以保护设备内存。',
          );
          _error = msg;
          return BookImportOutcome(errorMessage: msg);
        }
        builder.add(chunk);

        if (totalRead - lastReportedBytes >= reportStepBytes) {
          lastReportedBytes = totalRead;
          final readMb = (totalRead / (1024 * 1024)).toStringAsFixed(1);
          if (knownLength != null && knownLength > 0) {
            final totalMb = (knownLength / (1024 * 1024)).toStringAsFixed(1);
            final readRatio = (totalRead / knownLength).clamp(0.0, 1.0);
            _setImportProgress(
              _t(
                preferTraditional,
                '正在讀取本地檔案（$readMb / $totalMb MB）…',
                '正在读取本地文件（$readMb / $totalMb MB）…',
              ),
              0.03 + readRatio * 0.27,
            );
          } else {
            _setImportProgress(
              _t(
                preferTraditional,
                '正在讀取本地檔案（已讀取 $readMb MB）…',
                '正在读取本地文件（已读取 $readMb MB）…',
              ),
              0.18,
            );
          }
          // Yield a frame so the progress bar animates smoothly on huge files.
          await Future<void>.delayed(Duration.zero);
        }
      }

      final bytes = builder.takeBytes();
      if (bytes.isEmpty) {
        final msg = _t(
          preferTraditional,
          '無法讀取所選檔案（若檔案位於 iCloud 雲碟，請先在「檔案」App 下載至本機後再匯入）。',
          '无法读取所选文件（若文件位于 iCloud 云盘，请先在“文件”App 下载至本机后再导入）。',
        );
        _error = msg;
        return BookImportOutcome(errorMessage: msg);
      }

      return await _importLocalBytesCore(
        bytes: bytes,
        fileName: fileName,
        attested: attested,
        preferTraditional: preferTraditional,
        allowDuplicate: allowDuplicate,
        initialProgress: 0.30,
      );
    } catch (e) {
      _error = _t(preferTraditional, '匯入本地檔案失敗：$e', '导入本地文件失败：$e');
      return BookImportOutcome(errorMessage: _error);
    } finally {
      _isImporting = false;
      _importProgressLabel = null;
      _importProgress = null;
      _safeNotify();
    }
  }

  /// Imports a user-provided local `.epub`, `.txt`, or `.wbook.zip` file.
  ///
  /// Enforces user attestation BEFORE parsing any bytes, runs heavy parsing,
  /// hashing, word-count indexing, and disk serialization in background
  /// Isolates with live progress, and warms the ready-to-read cache before
  /// completing.
  Future<BookImportOutcome> importLocalBytes({
    required Uint8List bytes,
    required String fileName,
    required bool attested,
    bool preferTraditional = true,
    bool allowDuplicate = false,
  }) async {
    if (_isImporting) {
      return BookImportOutcome(
        errorMessage: _t(preferTraditional, '正在匯入其他書籍，請稍候。', '正在导入其他书籍，请稍候。'),
      );
    }

    _isImporting = true;
    _error = null;
    _statusMessage = null;
    _setImportProgress(
      _t(preferTraditional, '正在準備解析本地檔案…', '正在准备解析本地文件…'),
      0.10,
    );

    try {
      return await _importLocalBytesCore(
        bytes: bytes,
        fileName: fileName,
        attested: attested,
        preferTraditional: preferTraditional,
        allowDuplicate: allowDuplicate,
        initialProgress: 0.15,
      );
    } finally {
      _isImporting = false;
      _importProgressLabel = null;
      _importProgress = null;
      _safeNotify();
    }
  }

  Future<BookImportOutcome> _importLocalBytesCore({
    required Uint8List bytes,
    required String fileName,
    required bool attested,
    required bool preferTraditional,
    required bool allowDuplicate,
    required double initialProgress,
  }) async {
    try {
      final lower = fileName.toLowerCase().trim();
      final isBookPack = lower.endsWith('.wbook.zip') || lower.endsWith('.zip');
      final isEpub = lower.endsWith('.epub');
      final isTxt = lower.endsWith('.txt');

      if (!isBookPack && !isEpub && !isTxt) {
        final msg = _t(
          preferTraditional,
          '僅支援 .epub、.txt 與 .wbook.zip（BookPack）檔案。',
          '仅支持 .epub、.txt 与 .wbook.zip（BookPack）文件。',
        );
        _error = msg;
        return BookImportOutcome(errorMessage: msg);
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

      _setImportProgress(
        _t(preferTraditional, '正在背景解析章節與文字編碼…', '正在后台解析章节与文字编码…'),
        initialProgress + 0.12,
      );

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

      // 2. Compute SHA-256 contentHash & total wordCount in a background
      //    Isolate so 50–200 MB books never freeze the UI thread.
      _setImportProgress(
        _t(
          preferTraditional,
          '正在建立目錄索引與校驗內容（共 ${parsed.chapters.length} 章）…',
          '正在建立目录索引与校验内容（共 ${parsed.chapters.length} 章）…',
        ),
        0.68,
      );

      final chapters = parsed.chapters;
      final metrics = await Isolate.run<({String hash, int words})>(() {
        final hash = BookFactory.computeContentHash(chapters);
        final words = chapters.fold<int>(0, (sum, c) => sum + c.wordCount);
        return (hash: hash, words: words);
      });

      final book = _bookFactory.create(
        parsed: parsed,
        decision: decision,
        source: source,
        sourceName: isBookPack
            ? _t(preferTraditional, 'BookPack 匯入', 'BookPack 导入')
            : _t(preferTraditional, '本地檔案', '本地文件'),
        attestedAt: attestedAt,
        precomputedContentHash: metrics.hash,
        precomputedWordCount: metrics.words,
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

      // 3. Persist atomically in background Isolate & verify file on disk
      //    before exposing the book on the bookshelf.
      _setImportProgress(
        _t(preferTraditional, '正在寫入本機書庫並載入內容…', '正在写入本机书库并加载内容…'),
        0.86,
      );

      await _persistNewBook(book);

      _setImportProgress(
        _t(preferTraditional, '匯入完成，書籍已就緒！', '导入完成，书籍已就绪！'),
        1.0,
      );

      _statusMessage = integrityWarning
          ? _t(
              preferTraditional,
              '已匯入《${book.title}》（提醒：BookPack 雜湊驗證不符，內容可能曾被修改）',
              '已导入《${book.title}》（提醒：BookPack 哈希校验不符，内容可能曾被修改）',
            )
          : _t(preferTraditional, '已匯入《${book.title}》', '已导入《${book.title}》');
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
      _error = _t(
        preferTraditional,
        '檔案解析失敗：${e.message}',
        '文件解析失败：${e.message}',
      );
      return BookImportOutcome(errorMessage: _error);
    } catch (e) {
      _error = _t(preferTraditional, '匯入本地檔案失敗：$e', '导入本地文件失败：$e');
      return BookImportOutcome(errorMessage: _error);
    }
  }

  /// Loads full book data from memory hot-cache (0ms right after import or
  /// recent open) or from local storage inside a background Isolate.
  Future<Book?> loadFullBook(String bookId) async {
    if (_hotBook != null && _hotBook!.id == bookId) {
      return _hotBook;
    }
    final summary = summaryById(bookId);
    final loaded = await _libraryStore.loadBook(
      bookId,
      licenseHint: summary?.license,
    );
    if (loaded != null) {
      _hotBook = loaded;
    }
    return loaded;
  }

  /// Persists an updated [Book] (e.g. after AI book organization, chapter title
  /// rename/restore, or audiobook cast update) and syncs its library summary.
  Future<void> saveUpdatedBook(Book book) async {
    await _libraryStore.saveBook(book);
    if (_hotBook?.id == book.id) {
      _hotBook = book;
    }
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
    if (_hotBook?.id == bookId) {
      _hotBook = null;
    }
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

  static Future<({String hash, int words})> _computeBookMetrics(
    List<Chapter> chapters,
  ) async {
    var totalChars = 0;
    for (final chapter in chapters) {
      totalChars += chapter.content.length;
    }
    if (chapters.length < 50 && totalChars < 200000) {
      final hash = BookFactory.computeContentHash(chapters);
      final words = chapters.fold<int>(0, (sum, c) => sum + c.wordCount);
      return (hash: hash, words: words);
    }
    return Isolate.run<({String hash, int words})>(() {
      final hash = BookFactory.computeContentHash(chapters);
      final words = chapters.fold<int>(0, (sum, c) => sum + c.wordCount);
      return (hash: hash, words: words);
    });
  }

  Future<void> _persistNewBook(Book book) async {
    await _libraryStore.saveBook(book);
    final persisted = await _libraryStore.hasBookFile(book.id);
    if (!persisted) {
      throw const FileSystemException('書籍內容寫入驗證失敗，請重試。');
    }
    // Keep the validated book hot in memory so opening it right after import
    // is instantaneous with all chapters already hydrated.
    _hotBook = book;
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
