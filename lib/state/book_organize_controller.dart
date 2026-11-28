import 'package:flutter/foundation.dart';

import '../data/remote/ai_client.dart';
import '../domain/models/book.dart';
import '../domain/services/book_text_organizer.dart';
import 'library_controller.dart';
import 'reader_session_controller.dart';
import 'settings_controller.dart';

/// Chapter scope for 「書本整理」.
enum BookOrganizeScope { currentChapter, unorganizedChapters, allChapters }

/// Summary outcome returned by [BookOrganizeController.organizeBook].
class BookOrganizeOutcome {
  const BookOrganizeOutcome({
    this.organizedChapters = 0,
    this.aiCleanedChapters = 0,
    this.deterministicFallbackChapters = 0,
    this.cancelled = false,
    this.consentRequiredHost,
    this.errorMessage,
  });

  final int organizedChapters;
  final int aiCleanedChapters;
  final int deterministicFallbackChapters;
  final bool cancelled;
  final String? consentRequiredHost;
  final String? errorMessage;

  bool get needsConsent =>
      consentRequiredHost != null && consentRequiredHost!.isNotEmpty;
}

/// Orchestrates 「書本整理」 (BYOK AI + deterministic ad removal & fluency
/// repair) for any book in the library with live per-chapter progress,
/// cancellation, incremental persistence, and one-tap restore to original text.
class BookOrganizeController extends ChangeNotifier {
  BookOrganizeController({
    required LibraryController libraryController,
    ReaderSessionController? readerSessionController,
    AiStructurer? aiStructurer,
  }) : _library = libraryController,
       _readerSession = readerSessionController,
       _ai = aiStructurer;

  final LibraryController _library;
  final ReaderSessionController? _readerSession;
  final AiStructurer? _ai;

  bool _isOrganizing = false;
  bool _cancelRequested = false;
  String? _activeBookId;
  int _completedChapters = 0;
  int _totalChapters = 0;
  String? _currentChapterTitle;
  int _aiCleanedChapters = 0;
  int _fallbackChapters = 0;
  String? _statusMessage;
  String? _error;
  String? _consentRequiredHost;
  bool _disposed = false;

  bool get isOrganizing => _isOrganizing;
  String? get activeBookId => _activeBookId;
  int get completedChapters => _completedChapters;
  int get totalChapters => _totalChapters;
  String? get currentChapterTitle => _currentChapterTitle;
  int get aiCleanedChapters => _aiCleanedChapters;
  int get fallbackChapters => _fallbackChapters;
  String? get statusMessage => _statusMessage;
  String? get error => _error;
  String? get consentRequiredHost => _consentRequiredHost;

  double? get progress => _totalChapters > 0
      ? (_completedChapters / _totalChapters).clamp(0.0, 1.0)
      : null;

  bool isOrganizingBook(String bookId) =>
      _isOrganizing && _activeBookId == bookId;

  void cancel() {
    if (_isOrganizing) {
      _cancelRequested = true;
      _safeNotify();
    }
  }

  void clearMessages() {
    if (_statusMessage != null ||
        _error != null ||
        _consentRequiredHost != null) {
      _statusMessage = null;
      _error = null;
      _consentRequiredHost = null;
      _safeNotify();
    }
  }

  /// Organizes chapters of [bookId] according to [scope].
  ///
  /// When [useAi] is true and BYOK AI is configured, synchronously checks Apple
  /// 5.1.2(i) host consent BEFORE sending any chapter text. If consent is
  /// missing, returns immediately with [BookOrganizeOutcome.consentRequiredHost].
  /// Persists incrementally after every chapter so canceling never loses work.
  Future<BookOrganizeOutcome> organizeBook({
    required String bookId,
    required BookOrganizeScope scope,
    required SettingsController settingsController,
    required bool preferTraditional,
    bool useAi = true,
    int currentChapterIndex = 0,
  }) async {
    if (_isOrganizing) {
      final msg = preferTraditional ? '正在整理其他書籍，請稍候。' : '正在整理其他书籍，请稍候。';
      return BookOrganizeOutcome(errorMessage: msg);
    }

    final book = await _library.loadFullBook(bookId);
    if (book == null) {
      final msg = preferTraditional ? '找不到此書籍檔案。' : '找不到此书籍文件。';
      _error = msg;
      _safeNotify();
      return BookOrganizeOutcome(errorMessage: msg);
    }

    final settings = settingsController.settings;
    final canUseAi =
        useAi &&
        _ai != null &&
        settings.aiEnabled &&
        settingsController.hasApiKey;

    String? apiKey;
    if (canUseAi) {
      // Synchronous Apple 5.1.2(i) host consent pre-check BEFORE network I/O.
      try {
        final uri = validateRemoteAiBaseUrl(settings.aiBaseUrl);
        final targetHost = uri.host.toLowerCase();
        if (settings.aiConsentedHost == null ||
            settings.aiConsentedHost!.trim().toLowerCase() != targetHost) {
          _consentRequiredHost = targetHost;
          _error = null;
          _safeNotify();
          return BookOrganizeOutcome(consentRequiredHost: targetHost);
        }
      } on AiException catch (e) {
        _error = e.message;
        _safeNotify();
        return BookOrganizeOutcome(errorMessage: e.message);
      }

      apiKey = await settingsController.readApiKey();
      if (apiKey == null || apiKey.trim().isEmpty) {
        final msg = preferTraditional
            ? '請先在設定頁填寫遠端 AI API Key，或改用「僅本地規則整理」。'
            : '请先在设置页填写远程 AI API Key，或改用“仅本地规则整理”。';
        _error = msg;
        _safeNotify();
        return BookOrganizeOutcome(errorMessage: msg);
      }
    } else if (useAi) {
      final msg = preferTraditional
          ? '尚未啟用 BYOK AI 或尚未設定 API Key；已改用本地規則為您去廣告與優化斷行。'
          : '尚未启用 BYOK AI 或尚未设置 API Key；已改用本地规则为您去广告与优化断行。';
      _statusMessage = msg;
    }

    final targetIndices = _resolveTargetIndices(
      book: book,
      scope: scope,
      currentChapterIndex: currentChapterIndex,
    );
    if (targetIndices.isEmpty) {
      final msg = preferTraditional ? '所有章節均已整理完成。' : '所有章节均已整理完成。';
      _statusMessage = msg;
      _safeNotify();
      return const BookOrganizeOutcome(organizedChapters: 0);
    }

    _isOrganizing = true;
    _cancelRequested = false;
    _activeBookId = bookId;
    _completedChapters = 0;
    _totalChapters = targetIndices.length;
    _currentChapterTitle = null;
    _aiCleanedChapters = 0;
    _fallbackChapters = 0;
    _error = null;
    _consentRequiredHost = null;
    _safeNotify();

    var workingBook = book;
    var organizedCount = 0;
    var aiChapterCount = 0;
    var fallbackChapterCount = 0;
    var lastAiError = '';
    final runAi = canUseAi && apiKey != null && apiKey.trim().isNotEmpty;

    try {
      for (final chapterIdx in targetIndices) {
        if (_cancelRequested || _disposed) {
          break;
        }
        final chapter = workingBook.chapters[chapterIdx];
        _currentChapterTitle = chapter.title;
        _safeNotify();

        // Always start from originalContent if present when re-organizing all
        // chapters, or current content otherwise.
        final sourceText =
            (scope == BookOrganizeScope.allChapters &&
                chapter.originalContent != null)
            ? chapter.originalContent!
            : chapter.content;

        final deterministic = BookTextOrganizer.cleanDeterministically(
          sourceText,
          chapterTitle: chapter.title,
        );

        var finalChapterText = deterministic;
        var chapterUsedAi = false;
        var chapterFellBack = false;

        if (runAi) {
          final chunks = BookTextOrganizer.splitIntoChunks(deterministic);
          final cleanedChunks = <String>[];
          for (final chunk in chunks) {
            if (_cancelRequested || _disposed) {
              break;
            }
            try {
              final aiRaw = await _ai.organizeChapterChunk(
                baseUrl: settings.aiBaseUrl,
                apiKey: apiKey,
                model: settings.aiModel,
                consentedHost: settings.aiConsentedHost,
                chapterTitle: chapter.title,
                chunkText: chunk,
                preferTraditionalChinese: preferTraditional,
              );
              final validation = BookTextOrganizer.validateAiCleanedChunk(
                deterministicInput: chunk,
                aiOutput: aiRaw,
              );
              if (validation.accepted) {
                cleanedChunks.add(validation.text);
                chapterUsedAi = true;
              } else {
                cleanedChunks.add(chunk);
                chapterFellBack = true;
              }
            } on AiConsentRequiredException catch (e) {
              _consentRequiredHost = e.targetHost;
              return BookOrganizeOutcome(
                organizedChapters: organizedCount,
                aiCleanedChapters: aiChapterCount,
                deterministicFallbackChapters: fallbackChapterCount,
                consentRequiredHost: e.targetHost,
              );
            } on AiException catch (e) {
              lastAiError = e.message;
              cleanedChunks.add(chunk);
              chapterFellBack = true;
            } catch (e) {
              lastAiError = e.toString();
              cleanedChunks.add(chunk);
              chapterFellBack = true;
            }
          }

          if (_cancelRequested || _disposed) {
            break;
          }
          if (cleanedChunks.isNotEmpty) {
            finalChapterText = cleanedChunks.join('\n\n').trim();
          }
        }

        if (chapterUsedAi) {
          aiChapterCount++;
        } else if (runAi && chapterFellBack) {
          fallbackChapterCount++;
        }

        final updatedChapter = chapter.withOrganizedContent(finalChapterText);
        if (updatedChapter.content != chapter.content ||
            updatedChapter.originalContent != chapter.originalContent) {
          final updatedChapters = List<Chapter>.from(workingBook.chapters);
          updatedChapters[chapterIdx] = updatedChapter;
          workingBook = workingBook.copyWith(chapters: updatedChapters);
          await _library.saveUpdatedBook(workingBook);
          _readerSession?.syncOpenBook(workingBook);
        }

        organizedCount++;
        _completedChapters = organizedCount;
        _aiCleanedChapters = aiChapterCount;
        _fallbackChapters = fallbackChapterCount;
        _safeNotify();
      }

      if (_cancelRequested) {
        _statusMessage = preferTraditional
            ? '已中止整理，已保留前 $organizedCount 章的整理進度（可一鍵還原原文）。'
            : '已中止整理，已保留前 $organizedCount 章的整理进度（可一键还原原文）。';
      } else if (runAi && fallbackChapterCount > 0 && aiChapterCount == 0) {
        _statusMessage = preferTraditional
            ? '已完成 $organizedCount 章本地規則整理（AI 回應未通過保真校驗或連線異常${lastAiError.isNotEmpty ? '：$lastAiError' : ''}，已自動保護原文不遺失）。'
            : '已完成 $organizedCount 章本地规则整理（AI 响应未通过保真校验或连接异常${lastAiError.isNotEmpty ? '：$lastAiError' : ''}，已自动保护原文不丢失）。';
      } else if (runAi) {
        _statusMessage = preferTraditional
            ? '已完成 $organizedCount 章書本整理（AI 精修 $aiChapterCount 章${fallbackChapterCount > 0 ? '，規則保護 $fallbackChapterCount 章' : ''}，可隨時一鍵還原原文）。'
            : '已完成 $organizedCount 章书本整理（AI 精修 $aiChapterCount 章${fallbackChapterCount > 0 ? '，规则保护 $fallbackChapterCount 章' : ''}，可随时一键还原原文）。';
      } else {
        _statusMessage = preferTraditional
            ? '已完成 $organizedCount 章本地規則去廣告與斷行優化（可隨時一鍵還原原文）。'
            : '已完成 $organizedCount 章本地规则去广告与断行优化（可随时一键还原原文）。';
      }

      return BookOrganizeOutcome(
        organizedChapters: organizedCount,
        aiCleanedChapters: aiChapterCount,
        deterministicFallbackChapters: fallbackChapterCount,
        cancelled: _cancelRequested,
      );
    } catch (e) {
      final msg = preferTraditional ? '書本整理失敗：$e' : '书本整理失败：$e';
      _error = msg;
      return BookOrganizeOutcome(
        organizedChapters: organizedCount,
        aiCleanedChapters: aiChapterCount,
        deterministicFallbackChapters: fallbackChapterCount,
        errorMessage: msg,
      );
    } finally {
      _isOrganizing = false;
      _cancelRequested = false;
      _activeBookId = null;
      _currentChapterTitle = null;
      _safeNotify();
    }
  }

  /// Restores all organized chapters in [bookId] back to their verbatim
  /// `originalContent` in one tap.
  Future<int> restoreOriginalBookContent(
    String bookId, {
    bool preferTraditional = true,
  }) async {
    if (_isOrganizing) {
      return 0;
    }
    final book = await _library.loadFullBook(bookId);
    if (book == null) {
      return 0;
    }

    var restored = 0;
    final chapters = <Chapter>[];
    for (final c in book.chapters) {
      if (c.hasOrganizedContent) {
        chapters.add(c.restoreOriginalContent());
        restored++;
      } else {
        chapters.add(c);
      }
    }

    if (restored > 0) {
      final updated = book.copyWith(chapters: chapters);
      await _library.saveUpdatedBook(updated);
      _readerSession?.syncOpenBook(updated);
      _statusMessage = preferTraditional
          ? '已還原 $restored 個章節的原始正文。'
          : '已还原 $restored 个章节的原始正文。';
      _error = null;
      _safeNotify();
    }
    return restored;
  }

  static List<int> _resolveTargetIndices({
    required Book book,
    required BookOrganizeScope scope,
    required int currentChapterIndex,
  }) {
    if (book.chapters.isEmpty) {
      return const [];
    }
    switch (scope) {
      case BookOrganizeScope.currentChapter:
        final safe = currentChapterIndex.clamp(0, book.chapters.length - 1);
        return [safe];
      case BookOrganizeScope.unorganizedChapters:
        return [
          for (var i = 0; i < book.chapters.length; i++)
            if (!book.chapters[i].hasOrganizedContent) i,
        ];
      case BookOrganizeScope.allChapters:
        return [for (var i = 0; i < book.chapters.length; i++) i];
    }
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
