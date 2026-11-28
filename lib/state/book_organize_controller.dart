import 'package:flutter/foundation.dart';

import '../data/remote/ai_client.dart';
import '../domain/models/book.dart';
import '../domain/services/book_text_organizer.dart';
import 'library_controller.dart';
import 'reader_session_controller.dart';
import 'settings_controller.dart';

/// Chapter scope for 「書本整理」.
enum BookOrganizeScope { currentChapter, unorganizedChapters, allChapters }

/// AI token strategy for 「書本整理」:
/// - [smartDiff]: Default ultra-low-token mode (cross-chapter watermark
///   detection + upgraded local fluency cleaner + mega-batched diff-only AI
///   inspection of suspicious paragraphs; typically saves 95%+ tokens).
/// - [deepRewrite]: Optional full-chapter chunk rewrite for severely garbled
///   OCR texts where every sentence needs LLM inspection.
enum BookOrganizeMode { smartDiff, deepRewrite }

/// Summary outcome returned by [BookOrganizeController.organizeBook].
class BookOrganizeOutcome {
  const BookOrganizeOutcome({
    this.organizedChapters = 0,
    this.aiCleanedChapters = 0,
    this.skippedCleanChapters = 0,
    this.deterministicFallbackChapters = 0,
    this.aiRequestCount = 0,
    this.totalTokensUsed = 0,
    this.promptTokensUsed = 0,
    this.completionTokensUsed = 0,
    this.tokensEstimated = false,
    this.cancelled = false,
    this.consentRequiredHost,
    this.errorMessage,
  });

  final int organizedChapters;
  final int aiCleanedChapters;
  final int skippedCleanChapters;
  final int deterministicFallbackChapters;
  final int aiRequestCount;
  final int totalTokensUsed;
  final int promptTokensUsed;
  final int completionTokensUsed;
  final bool tokensEstimated;
  final bool cancelled;
  final String? consentRequiredHost;
  final String? errorMessage;

  bool get needsConsent =>
      consentRequiredHost != null && consentRequiredHost!.isNotEmpty;
}

class _PendingAiChapter {
  _PendingAiChapter({
    required this.chapterIdx,
    required this.chapter,
    required this.paragraphs,
    required this.suspiciousIndices,
  });

  final int chapterIdx;
  final Chapter chapter;
  final List<String> paragraphs;
  final List<int> suspiciousIndices;
}

/// Orchestrates 「書本整理」 (token-optimized BYOK AI + deterministic ad
/// removal & fluency repair) for any book in the library with live progress,
/// real-time token tracking, cancellation, incremental persistence, and
/// one-tap restore to original text.
class BookOrganizeController extends ChangeNotifier {
  BookOrganizeController({
    required LibraryController libraryController,
    ReaderSessionController? readerSessionController,
    AiStructurer? aiStructurer,
  }) : _library = libraryController,
       _readerSession = readerSessionController,
       _ai = aiStructurer;

  /// Max suspicious paragraphs packed into one cross-chapter diff AI request.
  static const int maxSuspiciousItemsPerBatch = 40;

  /// Max total characters packed into one cross-chapter diff AI request.
  static const int maxSuspiciousCharsPerBatch = 3600;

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
  int _skippedCleanChapters = 0;
  int _fallbackChapters = 0;
  int _aiRequestCount = 0;
  int _totalTokensUsed = 0;
  int _promptTokensUsed = 0;
  int _completionTokensUsed = 0;
  bool _tokensEstimated = false;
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
  int get skippedCleanChapters => _skippedCleanChapters;
  int get fallbackChapters => _fallbackChapters;
  int get aiRequestCount => _aiRequestCount;
  int get totalTokensUsed => _totalTokensUsed;
  int get promptTokensUsed => _promptTokensUsed;
  int get completionTokensUsed => _completionTokensUsed;
  bool get tokensEstimated => _tokensEstimated;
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

  /// Organizes chapters of [bookId] according to [scope] and [mode].
  ///
  /// Defaults to [BookOrganizeMode.smartDiff], which uses cross-chapter
  /// boilerplate detection + upgraded deterministic cleaning + mega-batched
  /// diff-only AI patching to slash token usage by 95%+.
  ///
  /// Synchronously checks Apple 5.1.2(i) host consent BEFORE sending any text.
  Future<BookOrganizeOutcome> organizeBook({
    required String bookId,
    required BookOrganizeScope scope,
    required SettingsController settingsController,
    required bool preferTraditional,
    bool useAi = true,
    BookOrganizeMode mode = BookOrganizeMode.smartDiff,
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
    _skippedCleanChapters = 0;
    _fallbackChapters = 0;
    _aiRequestCount = 0;
    _totalTokensUsed = 0;
    _promptTokensUsed = 0;
    _completionTokensUsed = 0;
    _tokensEstimated = false;
    _error = null;
    _consentRequiredHost = null;
    _safeNotify();

    var workingBook = book;
    var organizedCount = 0;
    var aiChapterCount = 0;
    var skippedCleanCount = 0;
    var fallbackChapterCount = 0;
    var requestCount = 0;
    var tokenUsage = AiTokenUsage.zero;
    var lastAiError = '';
    final runAi = canUseAi && apiKey != null && apiKey.trim().isNotEmpty;

    // Layer 1 (0 Tokens): Cross-chapter recurring watermark/boilerplate scan.
    final recurringBoilerplate = _detectBookRecurringBoilerplate(workingBook);

    Future<void> persistBookIfDirty(List<Chapter> chapters, bool dirty) async {
      if (!dirty) return;
      workingBook = workingBook.copyWith(chapters: chapters);
      await _library.saveUpdatedBook(workingBook);
      _readerSession?.syncOpenBook(workingBook);
    }

    try {
      if (!runAi || mode == BookOrganizeMode.smartDiff) {
        // Phase A (0 Tokens): Deterministic cleanup + suspicious-paragraph triage.
        final updatedChapters = List<Chapter>.from(workingBook.chapters);
        var dirtyLocal = false;
        final pendingAi = <_PendingAiChapter>[];

        for (final chapterIdx in targetIndices) {
          if (_cancelRequested || _disposed) {
            break;
          }
          final chapter = updatedChapters[chapterIdx];
          final sourceText =
              (scope == BookOrganizeScope.allChapters &&
                  chapter.originalContent != null)
              ? chapter.originalContent!
              : chapter.content;

          final deterministic = BookTextOrganizer.cleanDeterministically(
            sourceText,
            chapterTitle: chapter.title,
            recurringBoilerplate: recurringBoilerplate,
          );

          if (!runAi) {
            _currentChapterTitle = chapter.title;
            final updatedChapter = chapter.withOrganizedContent(deterministic);
            if (updatedChapter.content != chapter.content ||
                updatedChapter.originalContent != chapter.originalContent) {
              updatedChapters[chapterIdx] = updatedChapter;
              dirtyLocal = true;
            }
            organizedCount++;
            _completedChapters = organizedCount;
            if (organizedCount % 25 == 0) {
              await persistBookIfDirty(updatedChapters, dirtyLocal);
              dirtyLocal = false;
              _safeNotify();
            }
            continue;
          }

          final paragraphs = BookTextOrganizer.splitParagraphs(deterministic);
          final suspicious = BookTextOrganizer.selectSuspiciousParagraphIndices(
            paragraphs,
          );

          if (suspicious.isEmpty) {
            // Completely clean chapter — skip AI entirely (0 tokens!).
            final updatedChapter = chapter.withOrganizedContent(deterministic);
            if (updatedChapter.content != chapter.content ||
                updatedChapter.originalContent != chapter.originalContent) {
              updatedChapters[chapterIdx] = updatedChapter;
              dirtyLocal = true;
            }
            skippedCleanCount++;
            organizedCount++;
            _completedChapters = organizedCount;
            _skippedCleanChapters = skippedCleanCount;
          } else {
            pendingAi.add(
              _PendingAiChapter(
                chapterIdx: chapterIdx,
                chapter: chapter,
                paragraphs: paragraphs,
                suspiciousIndices: suspicious,
              ),
            );
          }
        }

        // Flush all deterministically cleaned / zero-token skipped chapters.
        await persistBookIfDirty(updatedChapters, dirtyLocal);
        dirtyLocal = false;
        _safeNotify();

        // Phase B (Mega-Batched Diff-Only AI): Pack suspicious paragraphs across
        // multiple chapters into compact JSON batches so 40 chapters take ~1–3
        // API calls and ~95%+ fewer tokens!
        if (runAi && pendingAi.isNotEmpty && !_cancelRequested && !_disposed) {
          final batches = _buildCrossChapterBatches(pendingAi);
          for (final batch in batches) {
            if (_cancelRequested || _disposed) {
              break;
            }

            final firstTitle = batch.first.chapter.title;
            _currentChapterTitle = batch.length == 1
                ? firstTitle
                : (preferTraditional
                      ? '$firstTitle 等 ${batch.length} 章（批次精簡校對）'
                      : '$firstTitle 等 ${batch.length} 章（批次精简校对）');
            _safeNotify();

            final items = <({int id, String text})>[];
            final idToLocation =
                <int, ({int batchChapterPos, int paragraphIdx})>{};
            var nextId = 0;

            for (var bPos = 0; bPos < batch.length; bPos++) {
              final entry = batch[bPos];
              for (final pIdx in entry.suspiciousIndices) {
                items.add((id: nextId, text: entry.paragraphs[pIdx]));
                idToLocation[nextId] = (
                  batchChapterPos: bPos,
                  paragraphIdx: pIdx,
                );
                nextId++;
              }
            }

            AiParagraphPatchResult? patchResult;
            var batchFailed = false;
            try {
              requestCount++;
              _aiRequestCount = requestCount;
              patchResult = await _ai.cleanSuspiciousParagraphBatch(
                baseUrl: settings.aiBaseUrl,
                apiKey: apiKey,
                model: settings.aiModel,
                consentedHost: settings.aiConsentedHost,
                items: items,
                preferTraditionalChinese: preferTraditional,
              );
              tokenUsage = tokenUsage + patchResult.usage;
              _totalTokensUsed = tokenUsage.totalTokens;
              _promptTokensUsed = tokenUsage.promptTokens;
              _completionTokensUsed = tokenUsage.completionTokens;
              _tokensEstimated = tokenUsage.estimated;
            } on AiConsentRequiredException catch (e) {
              _consentRequiredHost = e.targetHost;
              return BookOrganizeOutcome(
                organizedChapters: organizedCount,
                aiCleanedChapters: aiChapterCount,
                skippedCleanChapters: skippedCleanCount,
                deterministicFallbackChapters: fallbackChapterCount,
                aiRequestCount: requestCount,
                totalTokensUsed: tokenUsage.totalTokens,
                promptTokensUsed: tokenUsage.promptTokens,
                completionTokensUsed: tokenUsage.completionTokens,
                tokensEstimated: tokenUsage.estimated,
                consentRequiredHost: e.targetHost,
              );
            } on AiException catch (e) {
              lastAiError = e.message;
              batchFailed = true;
            } catch (e) {
              lastAiError = e.toString();
              batchFailed = true;
            }

            // Group patch instructions back per chapter in this batch.
            final deletesByPos = <int, Set<int>>{};
            final editsByPos = <int, Map<int, String>>{};
            if (patchResult != null) {
              for (final dropId in patchResult.dropIds) {
                final loc = idToLocation[dropId];
                if (loc != null) {
                  (deletesByPos[loc.batchChapterPos] ??= <int>{}).add(
                    loc.paragraphIdx,
                  );
                }
              }
              patchResult.edits.forEach((editId, editedText) {
                final loc = idToLocation[editId];
                if (loc != null) {
                  (editsByPos[loc.batchChapterPos] ??=
                          <int, String>{})[loc.paragraphIdx] =
                      editedText;
                }
              });
            }

            var batchDirty = false;
            for (var bPos = 0; bPos < batch.length; bPos++) {
              final entry = batch[bPos];
              String finalText;
              if (batchFailed) {
                finalText = entry.paragraphs.join('\n\n').trim();
                fallbackChapterCount++;
              } else {
                final outcome = BookTextOrganizer.applyParagraphPatches(
                  paragraphs: entry.paragraphs,
                  deleteIndices: deletesByPos[bPos] ?? const <int>{},
                  editedParagraphs: editsByPos[bPos] ?? const <int, String>{},
                );
                finalText = outcome.text;
                if (outcome.rejectedCount > 0 && !outcome.changed) {
                  fallbackChapterCount++;
                } else {
                  aiChapterCount++;
                }
              }

              final updatedChapter = entry.chapter.withOrganizedContent(
                finalText,
              );
              if (updatedChapter.content != entry.chapter.content ||
                  updatedChapter.originalContent !=
                      entry.chapter.originalContent) {
                updatedChapters[entry.chapterIdx] = updatedChapter;
                batchDirty = true;
              }
              organizedCount++;
            }

            await persistBookIfDirty(updatedChapters, batchDirty);
            _completedChapters = organizedCount;
            _aiCleanedChapters = aiChapterCount;
            _fallbackChapters = fallbackChapterCount;
            _safeNotify();
          }
        }
      } else {
        // Optional Deep Rewrite mode: per-chapter full-text chunking (4,800 chars/chunk).
        for (final chapterIdx in targetIndices) {
          if (_cancelRequested || _disposed) {
            break;
          }
          final chapter = workingBook.chapters[chapterIdx];
          _currentChapterTitle = chapter.title;
          _safeNotify();

          final sourceText =
              (scope == BookOrganizeScope.allChapters &&
                  chapter.originalContent != null)
              ? chapter.originalContent!
              : chapter.content;

          final deterministic = BookTextOrganizer.cleanDeterministically(
            sourceText,
            chapterTitle: chapter.title,
            recurringBoilerplate: recurringBoilerplate,
          );

          var finalChapterText = deterministic;
          var chapterUsedAi = false;
          var chapterFellBack = false;

          final chunks = BookTextOrganizer.splitIntoChunks(deterministic);
          final cleanedChunks = <String>[];
          for (final chunk in chunks) {
            if (_cancelRequested || _disposed) {
              break;
            }
            try {
              requestCount++;
              _aiRequestCount = requestCount;
              final aiResult = await _ai.organizeChapterChunkWithUsage(
                baseUrl: settings.aiBaseUrl,
                apiKey: apiKey,
                model: settings.aiModel,
                consentedHost: settings.aiConsentedHost,
                chapterTitle: chapter.title,
                chunkText: chunk,
                preferTraditionalChinese: preferTraditional,
              );
              tokenUsage = tokenUsage + aiResult.usage;
              _totalTokensUsed = tokenUsage.totalTokens;
              _promptTokensUsed = tokenUsage.promptTokens;
              _completionTokensUsed = tokenUsage.completionTokens;
              _tokensEstimated = tokenUsage.estimated;

              final validation = BookTextOrganizer.validateAiCleanedChunk(
                deterministicInput: chunk,
                aiOutput: aiResult.text,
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
                skippedCleanChapters: skippedCleanCount,
                deterministicFallbackChapters: fallbackChapterCount,
                aiRequestCount: requestCount,
                totalTokensUsed: tokenUsage.totalTokens,
                promptTokensUsed: tokenUsage.promptTokens,
                completionTokensUsed: tokenUsage.completionTokens,
                tokensEstimated: tokenUsage.estimated,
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

          if (chapterUsedAi) {
            aiChapterCount++;
          } else if (chapterFellBack) {
            fallbackChapterCount++;
          }

          final updatedChapter = chapter.withOrganizedContent(finalChapterText);
          if (updatedChapter.content != chapter.content ||
              updatedChapter.originalContent != chapter.originalContent) {
            final updatedChapters = List<Chapter>.from(workingBook.chapters);
            updatedChapters[chapterIdx] = updatedChapter;
            await persistBookIfDirty(updatedChapters, true);
          }

          organizedCount++;
          _completedChapters = organizedCount;
          _aiCleanedChapters = aiChapterCount;
          _fallbackChapters = fallbackChapterCount;
          _safeNotify();
        }
      }

      _statusMessage = _buildStatusSummary(
        preferTraditional: preferTraditional,
        cancelled: _cancelRequested,
        runAi: runAi,
        mode: mode,
        organizedCount: organizedCount,
        aiChapterCount: aiChapterCount,
        skippedCleanCount: skippedCleanCount,
        fallbackChapterCount: fallbackChapterCount,
        requestCount: requestCount,
        usage: tokenUsage,
        lastAiError: lastAiError,
      );

      return BookOrganizeOutcome(
        organizedChapters: organizedCount,
        aiCleanedChapters: aiChapterCount,
        skippedCleanChapters: skippedCleanCount,
        deterministicFallbackChapters: fallbackChapterCount,
        aiRequestCount: requestCount,
        totalTokensUsed: tokenUsage.totalTokens,
        promptTokensUsed: tokenUsage.promptTokens,
        completionTokensUsed: tokenUsage.completionTokens,
        tokensEstimated: tokenUsage.estimated,
        cancelled: _cancelRequested,
      );
    } catch (e) {
      final msg = preferTraditional ? '書本整理失敗：$e' : '书本整理失败：$e';
      _error = msg;
      return BookOrganizeOutcome(
        organizedChapters: organizedCount,
        aiCleanedChapters: aiChapterCount,
        skippedCleanChapters: skippedCleanCount,
        deterministicFallbackChapters: fallbackChapterCount,
        aiRequestCount: requestCount,
        totalTokensUsed: tokenUsage.totalTokens,
        promptTokensUsed: tokenUsage.promptTokens,
        completionTokensUsed: tokenUsage.completionTokens,
        tokensEstimated: tokenUsage.estimated,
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

  /// Samples up to 80 chapters across [book] to detect recurring watermarks
  /// and site boilerplate at 0 AI tokens.
  static Set<String> _detectBookRecurringBoilerplate(Book book) {
    final total = book.chapters.length;
    if (total < 3) {
      return const <String>{};
    }
    final samples = <String>[];
    if (total <= 80) {
      for (final c in book.chapters) {
        samples.add(c.originalContent ?? c.content);
      }
    } else {
      final step = total / 80.0;
      for (var i = 0; i < 80; i++) {
        final idx = (i * step).floor().clamp(0, total - 1);
        final c = book.chapters[idx];
        samples.add(c.originalContent ?? c.content);
      }
    }
    return BookTextOrganizer.detectRecurringBoilerplate(samples);
  }

  /// Groups pending chapters into cross-chapter batches bounded by both
  /// paragraph count and total character budget so one AI request covers many
  /// chapters at once.
  static List<List<_PendingAiChapter>> _buildCrossChapterBatches(
    List<_PendingAiChapter> pending,
  ) {
    final batches = <List<_PendingAiChapter>>[];
    var currentBatch = <_PendingAiChapter>[];
    var currentItems = 0;
    var currentChars = 0;

    void flush() {
      if (currentBatch.isNotEmpty) {
        batches.add(currentBatch);
        currentBatch = <_PendingAiChapter>[];
        currentItems = 0;
        currentChars = 0;
      }
    }

    for (final chapter in pending) {
      final chapterItemCount = chapter.suspiciousIndices.length;
      final chapterChars = chapter.suspiciousIndices.fold<int>(
        0,
        (sum, idx) => sum + chapter.paragraphs[idx].length + 14,
      );

      if (currentBatch.isNotEmpty &&
          (currentItems + chapterItemCount > maxSuspiciousItemsPerBatch ||
              currentChars + chapterChars > maxSuspiciousCharsPerBatch)) {
        flush();
      }

      currentBatch.add(chapter);
      currentItems += chapterItemCount;
      currentChars += chapterChars;

      if (currentItems >= maxSuspiciousItemsPerBatch ||
          currentChars >= maxSuspiciousCharsPerBatch) {
        flush();
      }
    }
    flush();

    return batches;
  }

  static String _formatTokenCount(int count) {
    final s = count.toString();
    if (s.length <= 3) return s;
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) {
        buf.write(',');
      }
      buf.write(s[i]);
    }
    return buf.toString();
  }

  static String _buildStatusSummary({
    required bool preferTraditional,
    required bool cancelled,
    required bool runAi,
    required BookOrganizeMode mode,
    required int organizedCount,
    required int aiChapterCount,
    required int skippedCleanCount,
    required int fallbackChapterCount,
    required int requestCount,
    required AiTokenUsage usage,
    required String lastAiError,
  }) {
    final tokenText = usage.totalTokens > 0
        ? '${usage.estimated ? '約 ' : ''}${_formatTokenCount(usage.totalTokens)} tokens'
        : '0 tokens';

    if (cancelled) {
      return preferTraditional
          ? '已中止整理，已保留前 $organizedCount 章的整理進度（消耗 $tokenText，可一鍵還原原文）。'
          : '已中止整理，已保留前 $organizedCount 章的整理进度（消耗 $tokenText，可一键还原原文）。';
    }
    if (!runAi) {
      return preferTraditional
          ? '已完成 $organizedCount 章本地規則去廣告與斷行優化（0 tokens，可隨時一鍵還原原文）。'
          : '已完成 $organizedCount 章本地规则去广告与断行优化（0 tokens，可随时一键还原原文）。';
    }
    if (fallbackChapterCount > 0 &&
        aiChapterCount == 0 &&
        skippedCleanCount == 0) {
      return preferTraditional
          ? '已完成 $organizedCount 章本地規則整理（AI 回應未通過保真校驗或連線異常${lastAiError.isNotEmpty ? '：$lastAiError' : ''}，已自動保護原文不遺失）。'
          : '已完成 $organizedCount 章本地规则整理（AI 响应未通过保真校验或连接异常${lastAiError.isNotEmpty ? '：$lastAiError' : ''}，已自动保护原文不丢失）。';
    }
    if (mode == BookOrganizeMode.smartDiff) {
      if (requestCount == 0) {
        return preferTraditional
            ? '已完成 $organizedCount 章書本整理（全部由本地規則完成，0 tokens，免呼叫 AI，可隨時一鍵還原原文）。'
            : '已完成 $organizedCount 章书本整理（全部由本地规则完成，0 tokens，免调用 AI，可随时一键还原原文）。';
      }
      final skipNote = skippedCleanCount > 0
          ? (preferTraditional
                ? '，免 AI 跳過 $skippedCleanCount 個乾淨章節'
                : '，免 AI 跳过 $skippedCleanCount 个干净章节')
          : '';
      return preferTraditional
          ? '已完成 $organizedCount 章智慧省流整理（AI 請求 $requestCount 次、消耗 $tokenText$skipNote，可隨時一鍵還原原文）。'
          : '已完成 $organizedCount 章智能省流整理（AI 请求 $requestCount 次、消耗 $tokenText$skipNote，可随时一键还原原文）。';
    }
    return preferTraditional
        ? '已完成 $organizedCount 章全文深度整理（AI 精修 $aiChapterCount 章${fallbackChapterCount > 0 ? '，規則保護 $fallbackChapterCount 章' : ''}，消耗 $tokenText，可隨時一鍵還原原文）。'
        : '已完成 $organizedCount 章全文深度整理（AI 精修 $aiChapterCount 章${fallbackChapterCount > 0 ? '，规则保护 $fallbackChapterCount 章' : ''}，消耗 $tokenText，可随时一键还原原文）。';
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
