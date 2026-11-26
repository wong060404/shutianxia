import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/remote/ai_client.dart';
import '../domain/models/audio_models.dart';
import '../domain/models/book.dart';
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
/// persistence with lifecycle flush, and BYOK AI chapter title rename/restore.
class ReaderSessionController extends ChangeNotifier {
  ReaderSessionController({
    required LibraryController libraryController,
    AiStructurer? aiStructurer,
    this.progressDebounce = const Duration(milliseconds: 500),
  }) : _library = libraryController,
       _ai = aiStructurer ?? AiStructurer();

  final LibraryController _library;
  final AiStructurer _ai;
  final Duration progressDebounce;

  Book? _openBook;
  ReadingProgress? _openProgress;
  bool _isLoadingBook = false;
  bool _isAiBusy = false;
  String? _aiStatus;
  String? _error;

  Timer? _debounceTimer;
  bool _hasPendingFlush = false;
  bool _disposed = false;

  Book? get openBook => _openBook;
  ReadingProgress? get openProgress => _openProgress;
  bool get isLoadingBook => _isLoadingBook;
  bool get isAiBusy => _isAiBusy;
  String? get aiStatus => _aiStatus;
  String? get error => _error;

  Future<Book?> openBookById(String bookId) async {
    await flushProgress();
    if (_disposed) return null;
    _isLoadingBook = true;
    _error = null;
    _aiStatus = null;
    notifyListeners();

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
      if (!_disposed) {
        notifyListeners();
      }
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
    notifyListeners();

    _debounceTimer?.cancel();
    _debounceTimer = Timer(progressDebounce, () {
      unawaited(flushProgress());
    });
  }

  /// Flushes any pending debounced progress immediately to `progress.json`
  /// and syncs `LibraryController` summary.
  Future<void> flushProgress() async {
    _debounceTimer?.cancel();
    _debounceTimer = null;
    if (_disposed || !_hasPendingFlush || _openProgress == null) {
      return;
    }
    _hasPendingFlush = false;
    _library.syncProgressSnapshot(_openProgress!);
    await _library.persistProgressMap();
  }

  Future<void> closeBook() async {
    await flushProgress();
    _openBook = null;
    _openProgress = null;
    _aiStatus = null;
    _error = null;
    notifyListeners();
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
    notifyListeners();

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
      notifyListeners();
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
      notifyListeners();
    }
    return restoredCount;
  }

  @override
  void dispose() {
    _disposed = true;
    _debounceTimer?.cancel();
    super.dispose();
  }
}
