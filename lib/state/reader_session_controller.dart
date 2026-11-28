import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/local/annotation_store.dart';
import '../data/local/reading_stats_store.dart';
import '../data/remote/ai_client.dart';
import '../domain/models/annotation.dart';
import '../domain/models/audio_models.dart';
import '../domain/models/book.dart';
import '../domain/models/reading_stats.dart';
import 'library_controller.dart';
import 'settings_controller.dart';

/// Result of triggering AI chapter title suggestion.
class AiTitleActionResult {
  const AiTitleActionResult({
    this.consentRequiredHost,
    this.updatedCount = 0,
    this.errorMessage,
  });

  final String? consentRequiredHost;
  final int updatedCount;
  final String? errorMessage;

  bool get needsConsent => consentRequiredHost != null;
  bool get isSuccess => errorMessage == null && !needsConsent;
}

/// Manages the active reading session, 500ms debounced reading progress
/// persistence with lifecycle flush, local bookmarks & highlight notes,
/// offline daily reading duration/streak stats, metadata editing, and BYOK AI
/// chapter title rename/restore.
class ReaderSessionController extends ChangeNotifier {
  ReaderSessionController({
    required LibraryController libraryController,
    AiStructurer? aiStructurer,
    this._annotationStore,
    this._statsStore,
    this.progressDebounce = const Duration(milliseconds: 500),
  }) : _library = libraryController,
       _ai = aiStructurer ?? AiStructurer();

  static const Uuid _uuid = Uuid();

  final LibraryController _library;
  final AiStructurer _ai;
  final AnnotationStore? _annotationStore;
  final ReadingStatsStore? _statsStore;
  final Duration progressDebounce;

  Book? _openBook;
  ReadingProgress? _openProgress;
  Map<String, BookAnnotations> _annotationsByBook = <String, BookAnnotations>{};
  ReadingStats _readingStats = ReadingStats.empty;
  bool _isLoadingBook = false;
  bool _isAiBusy = false;
  String? _aiStatus;
  String? _error;

  Timer? _debounceTimer;
  bool _hasPendingFlush = false;
  bool _hasPendingStatsFlush = false;
  bool _disposed = false;

  Book? get openBook => _openBook;
  ReadingProgress? get openProgress => _openProgress;
  ReadingStats get readingStats => _readingStats;
  bool get isLoadingBook => _isLoadingBook;
  bool get isAiBusy => _isAiBusy;
  String? get aiStatus => _aiStatus;
  String? get error => _error;

  BookAnnotations annotationsFor(String bookId) =>
      _annotationsByBook[bookId] ?? BookAnnotations(bookId: bookId);

  List<Bookmark> get openBookmarks =>
      _openBook == null ? const [] : annotationsFor(_openBook!.id).bookmarks;

  List<BookNote> get openNotes =>
      _openBook == null ? const [] : annotationsFor(_openBook!.id).notes;

  /// Loads persisted bookmarks, notes, and offline reading statistics at startup.
  Future<void> initialize() async {
    if (_annotationStore != null) {
      _annotationsByBook = await _annotationStore.loadAll();
    }
    if (_statsStore != null) {
      _readingStats = await _statsStore.load();
    }
    _safeNotify();
  }

  Future<Book?> openBookById(String bookId) async {
    if (_openBook != null && _openBook!.id == bookId) {
      _openProgress =
          _library.progressFor(bookId) ??
          _openProgress ??
          ReadingProgress(
            bookId: bookId,
            chapterIndex: 0,
            charOffset: 0,
            percent: 0.0,
            updatedAt: DateTime.now().toUtc(),
          );
      _isLoadingBook = false;
      _error = null;
      _safeNotify();
      return _openBook;
    }

    await flushProgress();
    if (_disposed) return null;
    _isLoadingBook = true;
    _error = null;
    _aiStatus = null;
    _safeNotify();

    try {
      final loaded = await _library.loadFullBook(bookId);
      if (_disposed) return null;
      if (loaded == null) {
        _openBook = null;
        _openProgress = null;
        _error = '找不到本地書籍內容檔（若為公版書且剛從 iCloud 還原，請重新下載正文）。';
        return null;
      }
      _openBook = loaded;
      _openProgress =
          _library.progressFor(bookId) ??
          ReadingProgress(
            bookId: bookId,
            chapterIndex: 0,
            charOffset: 0,
            percent: 0.0,
            updatedAt: DateTime.now().toUtc(),
          );
      return loaded;
    } catch (e) {
      _error = '無法開啟書籍：$e';
      return null;
    } finally {
      _isLoadingBook = false;
      _safeNotify();
    }
  }

  /// Updates in-memory reading progress immediately and schedules a debounced
  /// atomic disk write so rapid page turns never hammer flash storage.
  void saveProgress({
    required int chapterIndex,
    required int charOffset,
    required double percent,
    PlaybackMode mode = PlaybackMode.read,
  }) {
    final book = _openBook;
    if (_disposed || book == null) {
      return;
    }
    final clampedChapter = chapterIndex.clamp(0, book.chapters.length - 1);
    final chapterLen = book.chapters[clampedChapter].content.length;
    final clampedOffset = charOffset.clamp(0, chapterLen);

    final next = ReadingProgress(
      bookId: book.id,
      chapterIndex: clampedChapter,
      charOffset: clampedOffset,
      percent: percent.clamp(0.0, 1.0),
      lastPlaybackMode: mode,
      updatedAt: DateTime.now().toUtc(),
    );

    _openProgress = next;
    _hasPendingFlush = true;
    _safeNotify();

    _debounceTimer?.cancel();
    _debounceTimer = Timer(progressDebounce, () {
      unawaited(flushProgress());
    });
  }

  /// Records active reading time locally in seconds (never transmitted online).
  ///
  /// Pass [notify] = `false` when called from a widget's `dispose()` method so
  /// listeners are never notified while the widget tree is locked during unmount.
  void recordReadingSeconds(int seconds, {DateTime? now, bool notify = true}) {
    if (_disposed || seconds <= 0) {
      return;
    }
    _readingStats = _readingStats.recordSeconds(now ?? DateTime.now(), seconds);
    _hasPendingStatsFlush = true;
    if (notify) {
      _safeNotify();
    }
  }

  /// Updates the user's daily reading goal (5–240 minutes) and persists it
  /// locally right away.
  Future<void> updateDailyGoalMinutes(int minutes) async {
    if (_disposed) {
      return;
    }
    final next = _readingStats.withDailyGoalMinutes(minutes);
    if (next.dailyGoalMinutes == _readingStats.dailyGoalMinutes) {
      return;
    }
    _readingStats = next;
    _safeNotify();
    if (_statsStore != null) {
      _hasPendingStatsFlush = false;
      await _statsStore.save(_readingStats);
    }
  }

  /// Flushes any pending debounced progress & reading stats immediately to disk.
  Future<void> flushProgress() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_disposed) {
      return;
    }
    if (_hasPendingFlush && _openProgress != null) {
      _hasPendingFlush = false;
      _library.syncProgressSnapshot(_openProgress!);
      await _library.persistProgressMap();
    }
    if (_hasPendingStatsFlush && _statsStore != null) {
      _hasPendingStatsFlush = false;
      await _statsStore.save(_readingStats);
    }
  }

  /// Finds an existing bookmark falling within a visible page span.
  Bookmark? findBookmarkInRange({
    required int chapterIndex,
    required int startOffset,
    required int endOffset,
  }) {
    for (final bm in openBookmarks) {
      if (bm.chapterIndex == chapterIndex &&
          bm.charOffset >= startOffset &&
          bm.charOffset <= endOffset) {
        return bm;
      }
    }
    return null;
  }

  /// Toggles a bookmark at the given chapter position. Returns `true` if a new
  /// bookmark was added, or `false` if an existing bookmark on this page was
  /// removed.
  Future<bool> toggleBookmark({
    required int chapterIndex,
    required int charOffset,
    int? pageEndOffset,
    required String excerpt,
  }) async {
    final book = _openBook;
    if (_disposed || book == null) {
      return false;
    }
    final safeChapter = chapterIndex.clamp(0, book.chapters.length - 1);
    final endCheck = pageEndOffset ?? (charOffset + 120);
    final existing = findBookmarkInRange(
      chapterIndex: safeChapter,
      startOffset: charOffset,
      endOffset: endCheck,
    );
    if (existing != null) {
      await removeBookmark(existing.id);
      return false;
    }

    final cleanExcerpt = excerpt.replaceAll(RegExp(r'\s+'), ' ').trim();
    final preview = cleanExcerpt.length <= 60
        ? cleanExcerpt
        : '${cleanExcerpt.substring(0, 60)}…';

    final nextBookmark = Bookmark(
      id: _uuid.v4(),
      bookId: book.id,
      chapterIndex: safeChapter,
      charOffset: charOffset.clamp(
        0,
        book.chapters[safeChapter].content.length,
      ),
      chapterTitle: book.chapters[safeChapter].title,
      excerpt: preview,
      createdAt: DateTime.now().toUtc(),
    );

    final current = annotationsFor(book.id);
    final updated = current.copyWith(
      bookmarks: [nextBookmark, ...current.bookmarks],
    );
    await _saveBookAnnotations(book.id, updated);
    return true;
  }

  Future<void> removeBookmark(String bookmarkId, {String? bookId}) async {
    final targetBookId = bookId ?? _openBook?.id;
    if (_disposed || targetBookId == null) {
      return;
    }
    final current = annotationsFor(targetBookId);
    final nextList = current.bookmarks
        .where((b) => b.id != bookmarkId)
        .toList();
    if (nextList.length == current.bookmarks.length) {
      return;
    }
    await _saveBookAnnotations(
      targetBookId,
      current.copyWith(bookmarks: nextList),
    );
  }

  /// Adds a highlight quote and optional personal reading note.
  Future<BookNote?> addNote({
    required int chapterIndex,
    required int startOffset,
    required int endOffset,
    required String quote,
    String note = '',
    HighlightColor color = HighlightColor.vermilion,
  }) async {
    final book = _openBook;
    final trimmedQuote = quote.trim();
    if (_disposed || book == null || trimmedQuote.isEmpty) {
      return null;
    }
    final safeChapter = chapterIndex.clamp(0, book.chapters.length - 1);
    final maxLen = book.chapters[safeChapter].content.length;
    final safeStart = startOffset.clamp(0, maxLen);
    final safeEnd = endOffset.clamp(safeStart, maxLen);
    final now = DateTime.now().toUtc();

    final created = BookNote(
      id: _uuid.v4(),
      bookId: book.id,
      chapterIndex: safeChapter,
      startOffset: safeStart,
      endOffset: safeEnd,
      chapterTitle: book.chapters[safeChapter].title,
      quote: trimmedQuote,
      note: note.trim(),
      color: color,
      createdAt: now,
      updatedAt: now,
    );

    final current = annotationsFor(book.id);
    final updated = current.copyWith(notes: [created, ...current.notes]);
    await _saveBookAnnotations(book.id, updated);
    return created;
  }

  Future<void> updateNote({
    required String noteId,
    required String note,
    HighlightColor? color,
    String? bookId,
  }) async {
    final targetBookId = bookId ?? _openBook?.id;
    if (_disposed || targetBookId == null) {
      return;
    }
    final current = annotationsFor(targetBookId);
    final now = DateTime.now().toUtc();
    var changed = false;
    final nextList = <BookNote>[
      for (final item in current.notes)
        if (item.id == noteId)
          (() {
            changed = true;
            return item.copyWith(
              note: note.trim(),
              color: color,
              updatedAt: now,
            );
          })()
        else
          item,
    ];
    if (!changed) {
      return;
    }
    await _saveBookAnnotations(targetBookId, current.copyWith(notes: nextList));
  }

  Future<void> removeNote(String noteId, {String? bookId}) async {
    final targetBookId = bookId ?? _openBook?.id;
    if (_disposed || targetBookId == null) {
      return;
    }
    final current = annotationsFor(targetBookId);
    final nextList = current.notes.where((n) => n.id != noteId).toList();
    if (nextList.length == current.notes.length) {
      return;
    }
    await _saveBookAnnotations(targetBookId, current.copyWith(notes: nextList));
  }

  Future<void> deleteAnnotationsForBook(String bookId) async {
    if (_disposed || !_annotationsByBook.containsKey(bookId)) {
      return;
    }
    _annotationsByBook = Map<String, BookAnnotations>.from(_annotationsByBook)
      ..remove(bookId);
    _safeNotify();
    if (_annotationStore != null) {
      await _annotationStore.saveAll(_annotationsByBook);
    }
  }

  /// Updates the open book's title and author metadata locally (e.g. cleaning
  /// up filenames on locally imported TXT books).
  Future<bool> updateBookMetadata({
    required String title,
    required String author,
  }) async {
    final book = _openBook;
    final cleanTitle = title.trim();
    final cleanAuthor = author.trim().isEmpty ? '佚名' : author.trim();
    if (_disposed || book == null || cleanTitle.isEmpty) {
      return false;
    }
    final updated = book.copyWith(title: cleanTitle, author: cleanAuthor);
    await _library.saveUpdatedBook(updated);
    if (_disposed) {
      return false;
    }
    _openBook = updated;
    _safeNotify();
    return true;
  }

  /// Refreshes [_openBook] in-place when another controller (e.g.
  /// [BookOrganizeController]) persists updated chapter content for the
  /// currently open book.
  void syncOpenBook(Book updated) {
    if (_disposed || _openBook == null || _openBook!.id != updated.id) {
      return;
    }
    _openBook = updated;
    _safeNotify();
  }

  Future<void> _saveBookAnnotations(
    String bookId,
    BookAnnotations updated,
  ) async {
    final nextMap = Map<String, BookAnnotations>.from(_annotationsByBook);
    if (updated.isEmpty) {
      nextMap.remove(bookId);
    } else {
      nextMap[bookId] = updated;
    }
    _annotationsByBook = nextMap;
    _safeNotify();
    if (_annotationStore != null) {
      await _annotationStore.saveAll(_annotationsByBook);
    }
  }

  Future<void> closeBook() async {
    await flushProgress();
    _openBook = null;
    _openProgress = null;
    _aiStatus = null;
    _error = null;
    _safeNotify();
  }

  /// Requests BYOK AI chapter title suggestions for a batch of up to 24
  /// chapters starting at [batchStartIndex].
  ///
  /// Strictly enforces:
  /// - Apple 5.1.2(i) host-level explicit consent (returns
  ///   [AiTitleActionResult.consentRequiredHost] without touching network).
  /// - Extractive contract: ONLY updates [Chapter.title] while backing up
  ///   [Chapter.originalTitle]; NEVER modifies [Chapter.content].
  Future<AiTitleActionResult> suggestChapterTitles({
    required SettingsController settingsController,
    required bool preferTraditionalChinese,
    int batchStartIndex = 0,
  }) async {
    final book = _openBook;
    if (book == null) {
      return const AiTitleActionResult(errorMessage: '尚未開啟任何書籍。');
    }
    if (_isAiBusy) {
      return const AiTitleActionResult(errorMessage: 'AI 正在處理章節標題，請稍候。');
    }

    final settings = settingsController.settings;
    if (!settings.aiEnabled) {
      return const AiTitleActionResult(errorMessage: '請先在設定頁啟用 BYOK AI 功能。');
    }

    final apiKey = await settingsController.readApiKey();
    if (apiKey == null || apiKey.isEmpty) {
      return const AiTitleActionResult(errorMessage: '請先在設定頁填寫遠端 AI API Key。');
    }

    final start = batchStartIndex.clamp(0, book.chapters.length);
    final end = (start + AiStructurer.maxChaptersPerBatch).clamp(
      start,
      book.chapters.length,
    );
    if (start >= end) {
      return const AiTitleActionResult(updatedCount: 0);
    }

    _isAiBusy = true;
    _aiStatus = null;
    _safeNotify();

    try {
      final slice = book.chapters.sublist(start, end);
      final suggestions = await _ai.suggestChapterTitles(
        baseUrl: settings.aiBaseUrl,
        apiKey: apiKey,
        model: settings.aiModel,
        consentedHost: settings.aiConsentedHost,
        chapterContents: slice.map((c) => c.content).toList(),
        bookTitle: book.title,
        preferTraditionalChinese: preferTraditionalChinese,
      );

      final updatedChapters = List<Chapter>.from(book.chapters);
      var changed = 0;
      for (var i = 0; i < slice.length && i < suggestions.length; i++) {
        final suggestion = suggestions[i].trim();
        if (suggestion.isNotEmpty) {
          final original = updatedChapters[start + i];
          final renamed = original.withAiTitle(suggestion);
          if (renamed.title != original.title) {
            updatedChapters[start + i] = renamed;
            changed++;
          }
        }
      }

      if (changed > 0) {
        final updatedBook = book.copyWith(chapters: updatedChapters);
        _openBook = updatedBook;
        await _library.saveUpdatedBook(updatedBook);
      }

      _aiStatus = changed > 0
          ? '已更新第 ${start + 1}–$end 章中的 $changed 個章節標題（正文未改動，可一鍵還原）。'
          : 'AI 未回傳新的有效標題。';
      return AiTitleActionResult(updatedCount: changed);
    } on AiConsentRequiredException catch (e) {
      return AiTitleActionResult(consentRequiredHost: e.targetHost);
    } on AiException catch (e) {
      _aiStatus = e.message;
      return AiTitleActionResult(errorMessage: e.message);
    } catch (e) {
      _aiStatus = 'AI 建議標題失敗：$e';
      return AiTitleActionResult(errorMessage: _aiStatus);
    } finally {
      _isAiBusy = false;
      _safeNotify();
    }
  }

  /// Restores all AI-renamed chapters in the currently open book back to their
  /// original titles in one tap.
  Future<int> restoreOriginalChapterTitles() async {
    final book = _openBook;
    if (book == null) {
      return 0;
    }
    var restoredCount = 0;
    final restoredChapters = <Chapter>[];
    for (final chapter in book.chapters) {
      if (chapter.hasAiTitleOverride) {
        restoredChapters.add(chapter.restoreOriginalTitle());
        restoredCount++;
      } else {
        restoredChapters.add(chapter);
      }
    }

    if (restoredCount > 0) {
      final updatedBook = book.copyWith(chapters: restoredChapters);
      _openBook = updatedBook;
      await _library.saveUpdatedBook(updatedBook);
      _aiStatus = '已還原 $restoredCount 個原始章節標題。';
      _safeNotify();
    }
    return restoredCount;
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }
}
