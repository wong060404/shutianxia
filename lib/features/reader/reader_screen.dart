import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/art_assets.dart';
import '../../app/design_tokens.dart';
import '../../app/theme.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/annotation.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/audio_models.dart';
import '../../domain/models/book.dart';
import '../../domain/models/paginated_page.dart';
import '../../domain/services/chinese_script_converter.dart';
import '../../l10n/app_localizations.dart';
import '../../state/audio_player_controller.dart';
import '../../state/book_organize_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import '../audio/audio_sheets.dart';
import 'pagination/text_painter_paginator.dart';
import 'reader_page_turn.dart';
import 'reader_settings_sheet.dart';
import 'reader_sheets.dart';

/// Flagship immersive book reader featuring:
/// - Four WCAG AAA Eastern palettes (宣紙 / 古籍 / 竹青 / 松煙) + night dimming veil
/// - Five GPU-composited page-turn effects (仿真 / 覆蓋 / 平移 / 淡入 / 無動畫)
/// - Seamless cross-chapter swipe, one-handed tap mode & continuous vertical scroll
/// - Configurable auto-read mode (paginated auto-turn & smooth auto-scroll)
/// - Typography controls (font size, line height, letter spacing, first-line indent)
/// - Immersive ambient header & footer (chapter title, live clock, page & progress)
/// - One-tap bookmarks, inline ink-wash highlights & personal reading notes
/// - Fast offline in-book full-text search with exact jump-to-page navigation
/// - Smooth chapter progress scrubber slider & tabbed TOC / Bookmarks / Notes drawer
/// - Offline active reading timer synced to local daily reading statistics
class ReaderScreen extends StatefulWidget {
  const ReaderScreen({
    super.key,
    required this.bookId,
    this.initialChapterIndex = 0,
    this.initialCharOffset = 0,
  });

  final String bookId;
  final int initialChapterIndex;
  final int initialCharOffset;

  @override
  State<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends State<ReaderScreen>
    with WidgetsBindingObserver {
  static const double _ambientTopHeight = 28.0;
  static const double _topChromeHeight = 52.0;
  static const double _progressStripHeight = 26.0;
  static const double _bottomChromeHeight = 96.0;

  late int _chapterIndex;
  late int _anchorCharOffset;
  int _currentPageIndex = 0;
  bool _chromeVisible = true;
  double? _scrubberChapterValue;
  ReaderTheme _lastDayTheme = ReaderTheme.paper;
  double _scrollChapterFraction = 0.0;

  bool _autoReadActive = false;
  bool _autoReadPaused = false;
  double _autoReadPageProgress = 0.0;
  Timer? _autoReadTimer;
  Timer? _clockTimer;
  String _clockLabel = _formatClock(DateTime.now());
  DateTime? _lastOverscrollJumpAt;

  ReaderSessionController? _readerController;
  PageController? _pageController;
  final ScrollController _verticalScrollController = ScrollController();
  String? _cachedKey;
  List<PaginatedPage> _cachedPages = const [];
  final Map<String, List<PaginatedPage>> _chapterPagesCache =
      <String, List<PaginatedPage>>{};
  static const int _maxCachedChapters = 8;

  String? _scrollParagraphsKey;
  List<({String text, int startOffset})> _scrollParagraphs = const [];
  int _lastSyncedAudioChapter = -1;
  int _lastSyncedAudioSegment = -1;

  Timer? _readingTimer;
  DateTime _lastTickAt = DateTime.now();
  bool _appResumed = true;

  static String _formatClock(DateTime dt) {
    final h = dt.hour.toString().padLeft(2, '0');
    final m = dt.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  static bool _lineNeedsIndent(String line) =>
      line.trim().isNotEmpty &&
      !line.startsWith('\u3000') &&
      !line.startsWith('  ');

  static String _applyFirstLineIndent(String text) {
    if (text.isEmpty) {
      return text;
    }
    final lines = text.split('\n');
    final buffer = StringBuffer();
    for (var i = 0; i < lines.length; i++) {
      if (i > 0) {
        buffer.write('\n');
      }
      final line = lines[i];
      if (!_lineNeedsIndent(line)) {
        buffer.write(line);
      } else {
        buffer.write('\u3000\u3000$line');
      }
    }
    return buffer.toString();
  }

  /// Maps a character index in raw [Chapter.content] to the exact corresponding
  /// index in `_applyFirstLineIndent(raw)` so speech highlights and page turns
  /// stay locked 1:1 even when two-em first-line indentation is enabled.
  static int _mapRawToIndentedOffset(String raw, int rawOffset) {
    final target = rawOffset.clamp(0, raw.length);
    var rawPos = 0;
    var added = 0;
    final len = raw.length;
    while (rawPos <= target && rawPos <= len) {
      final nl = raw.indexOf('\n', rawPos);
      final lineEnd = nl == -1 ? len : nl;
      final line = raw.substring(rawPos, lineEnd);
      if (_lineNeedsIndent(line)) {
        added += 2;
      }
      if (target <= lineEnd) {
        return target + added;
      }
      rawPos = lineEnd + 1;
    }
    return target + added;
  }

  /// Inverse of [_mapRawToIndentedOffset]: maps an indented page offset back
  /// to the raw [Chapter.content] index.
  static int _mapIndentedToRawOffset(String raw, int indentedOffset) {
    if (indentedOffset <= 0 || raw.isEmpty) {
      return 0;
    }
    var rawPos = 0;
    var indPos = 0;
    final len = raw.length;
    while (rawPos < len) {
      final nl = raw.indexOf('\n', rawPos);
      final lineEnd = nl == -1 ? len : nl;
      final line = raw.substring(rawPos, lineEnd);
      final indent = _lineNeedsIndent(line) ? 2 : 0;
      final indLineStart = indPos + indent;
      final indLineEnd = indLineStart + (lineEnd - rawPos);
      if (indentedOffset <= indLineStart) {
        return rawPos;
      }
      if (indentedOffset <= indLineEnd) {
        return rawPos + (indentedOffset - indLineStart);
      }
      indPos = indLineEnd + (nl == -1 ? 0 : 1);
      rawPos = lineEnd + 1;
    }
    return len;
  }

  static String _displayText(String raw, ReaderScriptMode mode) =>
      ChineseScriptConverter.convert(raw, mode);

  static TextAlign _textAlignFor(ReaderTextAlign align) =>
      align == ReaderTextAlign.justify ? TextAlign.justify : TextAlign.start;

  static String _remainingChapterTimeLabel(
    Chapter chapter,
    double chapterFraction,
    AppLocalizations l10n,
  ) {
    final totalChars = chapter.content.length;
    if (totalChars <= 0) {
      return '';
    }
    final remainingChars =
        (totalChars * (1.0 - chapterFraction.clamp(0.0, 1.0))).round().clamp(
          0,
          totalChars,
        );
    if (remainingChars <= 0) {
      return '';
    }
    if (remainingChars < 225) {
      return l10n.readerChapterRemainingLessThanOne;
    }
    final minutes = (remainingChars / 450).ceil().clamp(1, 999);
    return l10n.readerChapterRemainingMinutes(minutes);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chapterIndex = widget.initialChapterIndex;
    _anchorCharOffset = widget.initialCharOffset;
    _lastTickAt = DateTime.now();
    _readingTimer = Timer.periodic(
      const Duration(seconds: 15),
      (_) => _recordElapsedReading(),
    );
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      final next = _formatClock(DateTime.now());
      if (next != _clockLabel) {
        setState(() => _clockLabel = next);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readerController = context.read<ReaderSessionController>();
    final theme = context.read<SettingsController>().settings.readerTheme;
    if (theme != ReaderTheme.night) {
      _lastDayTheme = theme;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _appResumed = true;
      _lastTickAt = DateTime.now();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      _recordElapsedReading();
      _appResumed = false;
      if (_autoReadActive && !_autoReadPaused && mounted) {
        setState(() => _autoReadPaused = true);
      }
      unawaited(_readerController?.flushProgress());
    }
  }

  void _recordElapsedReading({bool notify = true}) {
    if (!_appResumed) {
      return;
    }
    final now = DateTime.now();
    final seconds = now.difference(_lastTickAt).inSeconds;
    _lastTickAt = now;
    if (seconds > 0) {
      _readerController?.recordReadingSeconds(
        seconds,
        now: now,
        notify: notify,
      );
    }
  }

  @override
  void dispose() {
    _readingTimer?.cancel();
    _readingTimer = null;
    _autoReadTimer?.cancel();
    _autoReadTimer = null;
    _clockTimer?.cancel();
    _clockTimer = null;
    _recordElapsedReading(notify: false);
    WidgetsBinding.instance.removeObserver(this);
    _pageController?.dispose();
    _pageController = null;
    _verticalScrollController.dispose();
    unawaited(_readerController?.flushProgress());
    super.dispose();
  }

  void _startAutoRead() {
    if (!context.read<SettingsController>().settings.readerAutoReadEnabled) {
      return;
    }
    _autoReadTimer?.cancel();
    setState(() {
      _autoReadActive = true;
      _autoReadPaused = false;
      _autoReadPageProgress = 0.0;
      _chromeVisible = false;
    });
    _autoReadTimer = Timer.periodic(
      const Duration(milliseconds: 50),
      (_) => _tickAutoRead(),
    );
  }

  void _stopAutoRead({bool showFinishedToast = false}) {
    _autoReadTimer?.cancel();
    _autoReadTimer = null;
    if (!mounted) return;
    setState(() {
      _autoReadActive = false;
      _autoReadPaused = false;
      _autoReadPageProgress = 0.0;
    });
    if (showFinishedToast) {
      final l10n = AppLocalizations.of(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 2),
          content: Text(l10n.readerAutoReadFinishedToast),
        ),
      );
    }
  }

  void _toggleAutoReadPause() {
    if (!_autoReadActive) {
      _startAutoRead();
      return;
    }
    setState(() {
      _autoReadPaused = !_autoReadPaused;
    });
  }

  void _tickAutoRead() {
    if (!mounted || !_autoReadActive || _autoReadPaused) {
      return;
    }
    final book = _readerController?.openBook;
    if (book == null || book.id != widget.bookId) {
      _stopAutoRead();
      return;
    }
    final settings = context.read<SettingsController>().settings;
    if (!settings.readerAutoReadEnabled) {
      _stopAutoRead();
      return;
    }
    final speed = settings.readerAutoReadSpeed;

    if (settings.readerFlowMode == ReaderFlowMode.scrolled) {
      if (!_verticalScrollController.hasClients) {
        return;
      }
      final pos = _verticalScrollController.position;
      final step = 48.0 * speed * 0.05;
      final nextOffset = pos.pixels + step;
      if (nextOffset >= pos.maxScrollExtent - 1.0) {
        if (_chapterIndex < book.chapters.length - 1) {
          _jumpToLocation(book, _chapterIndex + 1);
        } else {
          _stopAutoRead(showFinishedToast: true);
        }
      } else {
        _verticalScrollController.jumpTo(nextOffset);
      }
      return;
    }

    // Paginated mode: smooth countdown progress bar -> turn page -> next chapter.
    final secondsPerPage = (12.0 / speed).clamp(3.0, 24.0);
    final nextProgress = _autoReadPageProgress + (0.05 / secondsPerPage);
    if (nextProgress >= 1.0) {
      setState(() => _autoReadPageProgress = 0.0);
      final turned = _turnNextPage(book, settings);
      if (!turned) {
        _stopAutoRead(showFinishedToast: true);
      }
    } else {
      setState(() => _autoReadPageProgress = nextProgress);
    }
  }

  void _ensurePaginated({
    required Chapter chapter,
    required double width,
    required double height,
    required AppSettings settings,
    required ReaderPalette palette,
  }) {
    final key =
        '${chapter.id}|${identityHashCode(chapter.content)}|${chapter.content.length}|'
        '${width.round()}x${height.round()}|'
        '${settings.readerFontSize}|${settings.readerLineHeight}|'
        '${settings.readerLetterSpacing}|${settings.readerParagraphSpacing}|'
        '${settings.readerFirstLineIndent}|${settings.readerScriptMode.name}|'
        '${settings.readerTextAlign.name}|'
        '${settings.readerFont.name}|${settings.customFontFamily ?? ''}|${settings.readerTheme.name}|'
        '${settings.readerMarginPreset.name}';
    if (_cachedKey == key) {
      return;
    }

    var pages = _chapterPagesCache.remove(key);
    if (pages == null) {
      final style = readerTextStyleFor(settings, palette);
      final converted = _displayText(
        chapter.content,
        settings.readerScriptMode,
      );
      final sourceText = settings.readerFirstLineIndent
          ? _applyFirstLineIndent(converted)
          : converted;
      pages = paginateChapterWithTextPainter(
        text: sourceText,
        width: width,
        height: height,
        style: style,
        textAlign: _textAlignFor(settings.readerTextAlign),
        paragraphSpacing: settings.readerParagraphSpacing,
      );
      if (_chapterPagesCache.length >= _maxCachedChapters) {
        _chapterPagesCache.remove(_chapterPagesCache.keys.first);
      }
    }
    _chapterPagesCache[key] = pages;

    _cachedKey = key;
    _cachedPages = pages;

    final restoredIndex = _pageIndexForOffset(pages, _anchorCharOffset);
    _currentPageIndex = restoredIndex;
    if (pages.isNotEmpty) {
      _anchorCharOffset = pages[restoredIndex].startCharOffset;
    }

    // Never dispose an attached PageController synchronously inside build/layout;
    // swap in a fresh controller keyed by `_cachedKey` and dispose the old one
    // safely after the current frame finishes detaching.
    final oldController = _pageController;
    _pageController = PageController(initialPage: restoredIndex);
    if (oldController != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        oldController.dispose();
      });
    }
  }

  int _pageIndexForOffset(List<PaginatedPage> pages, int charOffset) {
    if (pages.isEmpty) {
      return 0;
    }
    for (var i = 0; i < pages.length; i++) {
      if (pages[i].containsOffset(charOffset)) {
        return i;
      }
      if (pages[i].startCharOffset > charOffset) {
        return i > 0 ? i - 1 : 0;
      }
    }
    return pages.length - 1;
  }

  void _onPageChanged(Book book, int pageIndex) {
    if (pageIndex < 0 || pageIndex >= _cachedPages.length) {
      return;
    }
    final page = _cachedPages[pageIndex];
    setState(() {
      _currentPageIndex = pageIndex;
      _anchorCharOffset = page.startCharOffset;
      _autoReadPageProgress = 0.0;
    });

    final chapterFraction = _cachedPages.isEmpty
        ? 0.0
        : (pageIndex + 1) / _cachedPages.length;
    final overallPercent =
        (_chapterIndex + chapterFraction) / book.chapters.length;

    _readerController?.saveProgress(
      chapterIndex: _chapterIndex,
      charOffset: page.startCharOffset,
      percent: overallPercent,
    );
  }

  void _jumpToLocation(
    Book book,
    int nextChapterIndex, {
    int charOffset = 0,
    bool startAtLastPage = false,
  }) {
    final clamped = nextChapterIndex.clamp(0, book.chapters.length - 1);
    final targetContent = book.chapters[clamped].content;
    final targetOffset = startAtLastPage && targetContent.isNotEmpty
        ? targetContent.length - 1
        : charOffset.clamp(0, targetContent.length);

    setState(() {
      _chapterIndex = clamped;
      _anchorCharOffset = targetOffset;
      _currentPageIndex = 0;
      _autoReadPageProgress = 0.0;
      _scrollChapterFraction = targetContent.isEmpty
          ? 0.0
          : (targetOffset / targetContent.length).clamp(0.0, 1.0);
      _cachedKey = null;
      _cachedPages = const [];
    });

    if (_verticalScrollController.hasClients) {
      _verticalScrollController.jumpTo(0);
    }

    final fraction = targetContent.isEmpty
        ? 0.0
        : (targetOffset / targetContent.length).clamp(0.0, 1.0);
    _readerController?.saveProgress(
      chapterIndex: clamped,
      charOffset: targetOffset,
      percent: (clamped + fraction) / book.chapters.length,
    );
  }

  Duration _turnDurationFor(AppSettings settings) {
    final disableMotion = MediaQuery.of(context).disableAnimations;
    if (disableMotion ||
        settings.readerPageTurnEffect == ReaderPageTurnEffect.none) {
      return Duration.zero;
    }
    return switch (settings.readerPageTurnEffect) {
      ReaderPageTurnEffect.simulation => const Duration(milliseconds: 340),
      ReaderPageTurnEffect.cover => const Duration(milliseconds: 280),
      ReaderPageTurnEffect.fade => const Duration(milliseconds: 220),
      ReaderPageTurnEffect.slide => DesignTokens.motionStandard,
      ReaderPageTurnEffect.none => Duration.zero,
    };
  }

  bool _turnPreviousPage(Book book, AppSettings settings) {
    final duration = _turnDurationFor(settings);
    if (_currentPageIndex > 0) {
      if (duration == Duration.zero) {
        _pageController?.jumpToPage(_currentPageIndex - 1);
      } else {
        _pageController?.previousPage(
          duration: duration,
          curve: DesignTokens.motionCurve,
        );
      }
      return true;
    }
    if (_chapterIndex > 0) {
      _jumpToLocation(book, _chapterIndex - 1, startAtLastPage: true);
      return true;
    }
    return false;
  }

  bool _turnNextPage(Book book, AppSettings settings) {
    final duration = _turnDurationFor(settings);
    if (_currentPageIndex < _cachedPages.length - 1) {
      if (duration == Duration.zero) {
        _pageController?.jumpToPage(_currentPageIndex + 1);
      } else {
        _pageController?.nextPage(
          duration: duration,
          curve: DesignTokens.motionCurve,
        );
      }
      return true;
    }
    if (_chapterIndex < book.chapters.length - 1) {
      _jumpToLocation(book, _chapterIndex + 1);
      return true;
    }
    return false;
  }

  void _handleOverscrollChapterSwipe(Book book, double overscroll) {
    final now = DateTime.now();
    if (_lastOverscrollJumpAt != null &&
        now.difference(_lastOverscrollJumpAt!) <
            const Duration(milliseconds: 550)) {
      return;
    }
    if (overscroll > 18 &&
        _currentPageIndex >= _cachedPages.length - 1 &&
        _chapterIndex < book.chapters.length - 1) {
      _lastOverscrollJumpAt = now;
      _jumpToLocation(book, _chapterIndex + 1);
    } else if (overscroll < -18 &&
        _currentPageIndex == 0 &&
        _chapterIndex > 0) {
      _lastOverscrollJumpAt = now;
      _jumpToLocation(book, _chapterIndex - 1, startAtLastPage: true);
    }
  }

  void _handlePageTap(
    Book book,
    AppSettings settings,
    TapUpDetails details,
    double viewportWidth,
  ) {
    final dx = details.localPosition.dx;
    if (dx < viewportWidth * 0.28) {
      if (settings.readerTapTurnMode == ReaderTapTurnMode.oneHandNext) {
        _turnNextPage(book, settings);
      } else {
        _turnPreviousPage(book, settings);
      }
    } else if (dx > viewportWidth * 0.72) {
      _turnNextPage(book, settings);
    } else {
      setState(() => _chromeVisible = !_chromeVisible);
    }
  }

  ({int startOffset, int endOffset, String excerpt}) _currentVisibleSlice(
    Chapter chapter,
    ReaderFlowMode flowMode,
  ) {
    if (flowMode == ReaderFlowMode.paginated && _cachedPages.isNotEmpty) {
      final safeIdx = _currentPageIndex.clamp(0, _cachedPages.length - 1);
      final page = _cachedPages[safeIdx];
      return (
        startOffset: page.startCharOffset,
        endOffset: page.endCharOffset,
        excerpt: page.text,
      );
    }
    final content = chapter.content;
    final start = _anchorCharOffset.clamp(0, content.length);
    final end = (start + 160).clamp(start, content.length);
    return (
      startOffset: start,
      endOffset: end,
      excerpt: content.substring(start, end),
    );
  }

  Future<void> _handleToggleBookmark(
    Chapter chapter,
    ReaderFlowMode flowMode,
  ) async {
    final l10n = AppLocalizations.of(context);
    final slice = _currentVisibleSlice(chapter, flowMode);
    final added = await context.read<ReaderSessionController>().toggleBookmark(
      chapterIndex: _chapterIndex,
      charOffset: slice.startOffset,
      pageEndOffset: slice.endOffset,
      excerpt: slice.excerpt,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(
          added
              ? l10n.readerBookmarkAddedToast
              : l10n.readerBookmarkRemovedToast,
        ),
      ),
    );
  }

  Future<void> _handleAddNote(Chapter chapter, ReaderFlowMode flowMode) async {
    final l10n = AppLocalizations.of(context);
    final slice = _currentVisibleSlice(chapter, flowMode);
    final firstLine = slice.excerpt
        .split('\n')
        .map((line) => line.trim())
        .firstWhere((line) => line.isNotEmpty, orElse: () => slice.excerpt);
    final initialQuote = firstLine.length <= 80
        ? firstLine
        : firstLine.substring(0, 80);

    final result =
        await showDialog<({String quote, String note, HighlightColor color})>(
          context: context,
          builder: (_) => AddNoteDialog(initialQuote: initialQuote),
        );
    if (!mounted || result == null) {
      return;
    }

    // Anchor to exact quote position within the chapter when found verbatim.
    final foundIdx = chapter.content.indexOf(result.quote, slice.startOffset);
    final fallbackIdx = foundIdx != -1
        ? foundIdx
        : chapter.content.indexOf(result.quote);
    final start = fallbackIdx != -1 ? fallbackIdx : slice.startOffset;
    final end = (start + result.quote.length).clamp(
      start,
      chapter.content.length,
    );

    await context.read<ReaderSessionController>().addNote(
      chapterIndex: _chapterIndex,
      startOffset: start,
      endOffset: end,
      quote: result.quote,
      note: result.note,
      color: result.color,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 2),
        content: Text(l10n.readerNoteSavedToast),
      ),
    );
  }

  void _showNavigationSheet(Book book, {int initialTabIndex = 0}) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: false,
      builder: (_) => ReaderNavigationSheet(
        book: book,
        currentChapterIndex: _chapterIndex,
        initialTabIndex: initialTabIndex,
        onJumpToLocation: (chapterIdx, offset) {
          _jumpToLocation(book, chapterIdx, charOffset: offset);
        },
      ),
    );
  }

  void _showSearchSheet(Book book) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => InBookSearchSheet(
        book: book,
        onJumpToMatch: (chapterIdx, offset) {
          _jumpToLocation(book, chapterIdx, charOffset: offset);
        },
      ),
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: true,
      enableDrag: false,
      builder: (_) => ReaderSettingsSheet(onDisableAutoRead: _stopAutoRead),
    );
  }

  void _toggleDayNightTheme(AppSettings settings) {
    final controller = context.read<SettingsController>();
    if (settings.readerTheme == ReaderTheme.night) {
      controller.updateReaderSettings(readerTheme: _lastDayTheme);
    } else {
      _lastDayTheme = settings.readerTheme;
      controller.updateReaderSettings(readerTheme: ReaderTheme.night);
    }
  }

  AudioPlayerController? _watchOptionalAudio(BuildContext context) {
    try {
      return Provider.of<AudioPlayerController>(context);
    } on ProviderNotFoundException {
      return null;
    }
  }

  Future<void> _toggleReaderListening({
    required Book book,
    required int safeChapterIndex,
    required Chapter chapter,
    required AppSettings settings,
    required AudioPlayerController audioController,
  }) async {
    final state = audioController.state;
    final isActiveHere = state.bookId == book.id && state.hasActiveSession;
    if (isActiveHere) {
      await audioController.stop();
      return;
    }
    if (_autoReadActive) {
      _stopAutoRead();
    }
    final slice = _currentVisibleSlice(chapter, settings.readerFlowMode);
    final rawStartOffset =
        (settings.readerFlowMode == ReaderFlowMode.paginated &&
            settings.readerFirstLineIndent)
        ? _mapIndentedToRawOffset(chapter.content, slice.startOffset)
        : slice.startOffset;
    var res = await audioController.startListening(
      book: book,
      chapterIndex: safeChapterIndex,
      charOffset: rawStartOffset,
    );
    if (!mounted) return;
    if (res.needsConsent && res.consentRequiredHost != null) {
      final agreed = await showAudioThirdPartyConsentDialog(
        context,
        host: res.consentRequiredHost!,
        isCloudTts: true,
      );
      if (agreed && mounted) {
        res = await audioController.startListening(
          book: book,
          chapterIndex: safeChapterIndex,
          charOffset: rawStartOffset,
        );
      }
      return;
    }
    if (!res.ok && res.errorMessage != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.errorMessage!)));
    }
  }

  void _syncPageWithAudio(
    Book book,
    AudioPlaybackState audioState,
    Chapter chapter,
    AppSettings settings,
  ) {
    if (_lastSyncedAudioChapter == audioState.chapterIndex &&
        _lastSyncedAudioSegment == audioState.activeSegmentIndex) {
      return;
    }
    _lastSyncedAudioChapter = audioState.chapterIndex;
    _lastSyncedAudioSegment = audioState.activeSegmentIndex;

    final rawTargetOffset = audioState.activeSegmentStartOffset;
    if (audioState.chapterIndex != _chapterIndex) {
      final nextChapterContent =
          (audioState.chapterIndex >= 0 &&
              audioState.chapterIndex < book.chapters.length)
          ? book.chapters[audioState.chapterIndex].content
          : '';
      final jumpOffset =
          (settings.readerFlowMode == ReaderFlowMode.paginated &&
              settings.readerFirstLineIndent)
          ? _mapRawToIndentedOffset(nextChapterContent, rawTargetOffset)
          : rawTargetOffset;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _jumpToLocation(book, audioState.chapterIndex, charOffset: jumpOffset);
      });
      return;
    }

    if (settings.readerFlowMode == ReaderFlowMode.paginated &&
        _cachedPages.isNotEmpty) {
      final paginatedOffset = settings.readerFirstLineIndent
          ? _mapRawToIndentedOffset(chapter.content, rawTargetOffset)
          : rawTargetOffset;
      final targetPage = _cachedPages.indexWhere(
        (p) =>
            paginatedOffset >= p.startCharOffset &&
            paginatedOffset < p.endCharOffset,
      );
      if (targetPage != -1 && targetPage != _currentPageIndex) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          final pc = _pageController;
          if (pc != null && pc.hasClients) {
            pc.animateToPage(
              targetPage,
              duration: _turnDurationFor(settings),
              curve: DesignTokens.motionCurve,
            );
          }
        });
      }
    } else if (settings.readerFlowMode == ReaderFlowMode.scrolled &&
        _verticalScrollController.hasClients &&
        chapter.content.isNotEmpty) {
      final maxExtent = _verticalScrollController.position.maxScrollExtent;
      if (maxExtent > 0) {
        final targetPx =
            ((rawTargetOffset / chapter.content.length).clamp(0.0, 1.0)) *
            maxExtent;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || !_verticalScrollController.hasClients) return;
          if ((_verticalScrollController.offset - targetPx).abs() > 140) {
            _verticalScrollController.animateTo(
              targetPx,
              duration: DesignTokens.motionStandard,
              curve: Curves.easeOutCubic,
            );
          }
        });
      }
    }
  }

  /// Renders page or chapter text with translucent ink-wash highlight spans
  /// for saved [BookNote] ranges and optional live audiobook spoken range.
  TextSpan _buildHighlightedTextSpan({
    required String text,
    required int baseCharOffset,
    required List<BookNote> chapterNotes,
    required TextStyle baseStyle,
    required ReaderTheme readerTheme,
    int? activeSpeechStart,
    int? activeSpeechEnd,
    Color? activeSpeechColor,
  }) {
    final pageEnd = baseCharOffset + text.length;
    final hasSpeechOverlap =
        activeSpeechStart != null &&
        activeSpeechEnd != null &&
        activeSpeechColor != null &&
        activeSpeechEnd > baseCharOffset &&
        activeSpeechStart < pageEnd;

    if (text.isEmpty || (chapterNotes.isEmpty && !hasSpeechOverlap)) {
      return TextSpan(text: text, style: baseStyle);
    }

    final overlapping =
        chapterNotes
            .where(
              (n) => n.endOffset > baseCharOffset && n.startOffset < pageEnd,
            )
            .toList()
          ..sort((a, b) => a.startOffset.compareTo(b.startOffset));

    if (overlapping.isEmpty && !hasSpeechOverlap) {
      return TextSpan(text: text, style: baseStyle);
    }

    final boundaries = <int>{0, text.length};
    for (final note in overlapping) {
      boundaries.add((note.startOffset - baseCharOffset).clamp(0, text.length));
      boundaries.add((note.endOffset - baseCharOffset).clamp(0, text.length));
    }
    final int speechRelStart = hasSpeechOverlap
        ? (activeSpeechStart - baseCharOffset).clamp(0, text.length)
        : 0;
    final int speechRelEnd = hasSpeechOverlap
        ? (activeSpeechEnd - baseCharOffset).clamp(0, text.length)
        : 0;
    if (hasSpeechOverlap) {
      boundaries.add(speechRelStart);
      boundaries.add(speechRelEnd);
    }

    final sortedBounds = boundaries.toList()..sort();
    final spans = <InlineSpan>[];

    for (var i = 0; i < sortedBounds.length - 1; i++) {
      final start = sortedBounds[i];
      final end = sortedBounds[i + 1];
      if (end <= start) continue;

      final inSpeech =
          hasSpeechOverlap && start >= speechRelStart && end <= speechRelEnd;
      Color? noteColor;
      for (final note in overlapping) {
        final nStart = (note.startOffset - baseCharOffset).clamp(
          0,
          text.length,
        );
        final nEnd = (note.endOffset - baseCharOffset).clamp(0, text.length);
        if (start >= nStart && end <= nEnd) {
          noteColor = highlightTintFor(note.color, readerTheme);
          break;
        }
      }

      final bgColor = inSpeech ? activeSpeechColor : noteColor;
      spans.add(
        TextSpan(
          text: text.substring(start, end),
          style: bgColor == null ? null : TextStyle(backgroundColor: bgColor),
        ),
      );
    }

    return TextSpan(style: baseStyle, children: spans);
  }

  Future<void> _handleOrganizeCurrentChapter(
    Book book,
    int chapterIndex,
  ) async {
    final l10n = AppLocalizations.of(context);
    final organize = context.read<BookOrganizeController>();
    final settings = context.read<SettingsController>();
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;
    final useAi = settings.aiReady;

    var outcome = await organize.organizeBook(
      bookId: book.id,
      scope: BookOrganizeScope.currentChapter,
      settingsController: settings,
      preferTraditional: preferTraditional,
      useAi: useAi,
      currentChapterIndex: chapterIndex,
    );
    if (!mounted) return;

    if (outcome.needsConsent) {
      final host = outcome.consentRequiredHost!;
      final agreed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(l10n.organizeConsentTitle),
          content: SingleChildScrollView(
            child: Text(l10n.organizeConsentBody(host)),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(l10n.actionCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(l10n.aiConsentApprove),
            ),
          ],
        ),
      );
      if (!mounted || agreed != true) return;
      await settings.grantAiConsentForHost(host);
      if (!mounted) return;

      outcome = await organize.organizeBook(
        bookId: book.id,
        scope: BookOrganizeScope.currentChapter,
        settingsController: settings,
        preferTraditional: preferTraditional,
        useAi: useAi,
        currentChapterIndex: chapterIndex,
      );
    }

    if (!mounted) return;
    final feedback = outcome.errorMessage ?? organize.statusMessage;
    if (feedback != null && feedback.isNotEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(feedback)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final disableMotion = MediaQuery.of(context).disableAnimations;
    final animDuration = disableMotion
        ? Duration.zero
        : DesignTokens.motionTheme;

    final book = context.select<ReaderSessionController, Book?>(
      (controller) => controller.openBook,
    );
    final annotations = context
        .select<ReaderSessionController, BookAnnotations>(
          (controller) => controller.annotationsFor(widget.bookId),
        );
    final settings = context.select<SettingsController, AppSettings>(
      (controller) => controller.settings,
    );
    final audioController = _watchOptionalAudio(context);
    final audioState = audioController?.state;

    if (book == null || book.id != widget.bookId) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.readerTitleFallback)),
        body: Center(child: Text(l10n.readerBookNotFound)),
      );
    }

    final safeChapterIndex = _chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeChapterIndex];
    final isAudioActive =
        audioState != null &&
        audioState.bookId == book.id &&
        audioState.hasActiveSession;
    final bool hasSpeechHighlight =
        isAudioActive &&
        audioState.chapterIndex == safeChapterIndex &&
        audioState.activeSegmentIndex >= 0 &&
        audioState.activeSegmentEndOffset > audioState.activeSegmentStartOffset;
    final int? activeSpeechStart = hasSpeechHighlight
        ? audioState.activeSegmentStartOffset
        : null;
    final int? activeSpeechEnd = hasSpeechHighlight
        ? audioState.activeSegmentEndOffset
        : null;

    final palette = readerPaletteFor(settings.readerTheme);
    final textStyle = readerTextStyleFor(settings, palette);
    final horizontalMargin = settings.readerMarginPreset.horizontalPadding;
    final chapterNotes = annotations.notes
        .where((n) => n.chapterIndex == safeChapterIndex)
        .toList();

    final paperTexture = ArtAssets.paperTextureFor(settings.readerTheme);

    return Scaffold(
      backgroundColor: palette.background,
      body: Stack(
        children: [
          Positioned.fill(
            child: AnimatedContainer(
              duration: animDuration,
              curve: DesignTokens.motionCurve,
              decoration: BoxDecoration(
                color: palette.background,
                image: paperTexture == null
                    ? null
                    : DecorationImage(
                        image: AssetImage(paperTexture),
                        repeat: ImageRepeat.repeat,
                        opacity: 0.24,
                        filterQuality: FilterQuality.low,
                      ),
              ),
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, constraints) {
              final pageWidth = (constraints.maxWidth - horizontalMargin * 2)
                  .clamp(80.0, double.infinity);
              final double ambientTopHeight = settings.readerShowStatusBar
                  ? _ambientTopHeight
                  : 8.0;
              final viewportHeight =
                  constraints.maxHeight -
                  ambientTopHeight -
                  _progressStripHeight;
              final pageHeight = (viewportHeight - 24).clamp(
                80.0,
                double.infinity,
              );

              if (settings.readerFlowMode == ReaderFlowMode.paginated) {
                _ensurePaginated(
                  chapter: chapter,
                  width: pageWidth,
                  height: pageHeight,
                  settings: settings,
                  palette: palette,
                );
              }

              if (audioState != null &&
                  audioState.bookId == book.id &&
                  audioState.isPlaying) {
                _syncPageWithAudio(book, audioState, chapter, settings);
              }

              final slice = _currentVisibleSlice(
                chapter,
                settings.readerFlowMode,
              );
              final isBookmarked = annotations.bookmarks.any(
                (bm) =>
                    bm.chapterIndex == safeChapterIndex &&
                    bm.charOffset >= slice.startOffset &&
                    bm.charOffset <= slice.endOffset,
              );

              final chapterFraction =
                  settings.readerFlowMode == ReaderFlowMode.scrolled
                  ? _scrollChapterFraction
                  : (_cachedPages.isEmpty
                        ? 0.0
                        : (_currentPageIndex + 1) / _cachedPages.length);
              final overallProgress =
                  (safeChapterIndex + chapterFraction) / book.chapters.length;

              final scrubbingChapterIdx = _scrubberChapterValue?.round().clamp(
                0,
                book.chapters.length - 1,
              );
              final displayChapterTitle = _displayText(
                chapter.title,
                settings.readerScriptMode,
              );
              final remainingTimeLabel = _remainingChapterTimeLabel(
                chapter,
                chapterFraction,
                l10n,
              );

              return Stack(
                children: [
                  // Main book canvas (paginated PageView OR continuous vertical scroll).
                  Positioned.fill(
                    child: Column(
                      children: [
                        SizedBox(
                          height: ambientTopHeight,
                          child:
                              (!_chromeVisible && settings.readerShowStatusBar)
                              ? MediaQuery.withClampedTextScaling(
                                  maxScaleFactor: 1.2,
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      horizontalMargin,
                                      4,
                                      horizontalMargin,
                                      2,
                                    ),
                                    child: Align(
                                      alignment: Alignment.bottomLeft,
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              displayChapterTitle,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                color: palette.secondaryText,
                                                fontSize: 11.5,
                                              ),
                                            ),
                                          ),
                                          if (remainingTimeLabel
                                              .isNotEmpty) ...[
                                            const SizedBox(width: 12),
                                            Text(
                                              remainingTimeLabel,
                                              maxLines: 1,
                                              style: TextStyle(
                                                color: palette.secondaryText,
                                                fontSize: 11,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        Expanded(
                          child:
                              settings.readerFlowMode == ReaderFlowMode.scrolled
                              ? _buildScrolledReader(
                                  book: book,
                                  chapter: chapter,
                                  safeChapterIndex: safeChapterIndex,
                                  chapterNotes: chapterNotes,
                                  horizontalMargin: horizontalMargin,
                                  textStyle: textStyle,
                                  palette: palette,
                                  settings: settings,
                                  l10n: l10n,
                                  activeSpeechStart: activeSpeechStart,
                                  activeSpeechEnd: activeSpeechEnd,
                                )
                              : _buildPaginatedReader(
                                  book: book,
                                  chapterNotes: chapterNotes,
                                  horizontalMargin: horizontalMargin,
                                  maxWidth: constraints.maxWidth,
                                  textStyle: textStyle,
                                  palette: palette,
                                  settings: settings,
                                  l10n: l10n,
                                  activeSpeechStart:
                                      (activeSpeechStart != null &&
                                          settings.readerFirstLineIndent)
                                      ? _mapRawToIndentedOffset(
                                          chapter.content,
                                          activeSpeechStart,
                                        )
                                      : activeSpeechStart,
                                  activeSpeechEnd:
                                      (activeSpeechEnd != null &&
                                          settings.readerFirstLineIndent)
                                      ? _mapRawToIndentedOffset(
                                          chapter.content,
                                          activeSpeechEnd,
                                        )
                                      : activeSpeechEnd,
                                ),
                        ),
                        // Fixed-height persistent reading progress & ambient info strip.
                        SizedBox(
                          height: _progressStripHeight,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3,
                            child: Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: horizontalMargin,
                              ),
                              child: Row(
                                children: [
                                  if (!_chromeVisible &&
                                      settings.readerShowStatusBar) ...[
                                    Text(
                                      _clockLabel,
                                      style: TextStyle(
                                        color: palette.secondaryText,
                                        fontSize: 11,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                  ],
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value:
                                            (_autoReadActive &&
                                                settings.readerFlowMode ==
                                                    ReaderFlowMode.paginated)
                                            ? _autoReadPageProgress.clamp(
                                                0.0,
                                                1.0,
                                              )
                                            : overallProgress.clamp(0.0, 1.0),
                                        minHeight: 2.5,
                                        color: palette.accent,
                                        backgroundColor: palette.border,
                                      ),
                                    ),
                                  ),
                                  if (!_chromeVisible &&
                                      settings.readerShowStatusBar &&
                                      settings.readerFlowMode ==
                                          ReaderFlowMode.paginated &&
                                      _cachedPages.isNotEmpty) ...[
                                    const SizedBox(width: 10),
                                    Text(
                                      '${_currentPageIndex + 1}/${_cachedPages.length}',
                                      style: TextStyle(
                                        color: palette.secondaryText,
                                        fontSize: 11,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                  const SizedBox(width: 10),
                                  Text(
                                    '${(overallProgress * 100).round()}%',
                                    style: TextStyle(
                                      color: palette.secondaryText,
                                      fontSize: 11,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Floating Auto-Read control pill when auto-read is active and
                  // chrome is visible (or paused).
                  if (_autoReadActive && (_chromeVisible || _autoReadPaused))
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: _chromeVisible ? _bottomChromeHeight + 14 : 32,
                      child: Center(
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.15,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              border: Border.all(color: palette.border),
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusPill,
                              ),
                            ),
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 4,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.remove_circle_outline,
                                    size: 19,
                                    color: palette.text,
                                  ),
                                  onPressed: () {
                                    context
                                        .read<SettingsController>()
                                        .updateReaderSettings(
                                          readerAutoReadSpeed:
                                              (settings.readerAutoReadSpeed -
                                                      0.25)
                                                  .clamp(0.5, 3.0),
                                        );
                                  },
                                ),
                                Text(
                                  '${settings.readerAutoReadSpeed.toStringAsFixed(1)}x',
                                  style: TextStyle(
                                    color: palette.text,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(
                                    Icons.add_circle_outline,
                                    size: 19,
                                    color: palette.text,
                                  ),
                                  onPressed: () {
                                    context
                                        .read<SettingsController>()
                                        .updateReaderSettings(
                                          readerAutoReadSpeed:
                                              (settings.readerAutoReadSpeed +
                                                      0.25)
                                                  .clamp(0.5, 3.0),
                                        );
                                  },
                                ),
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: _toggleAutoReadPause,
                                  icon: Icon(
                                    _autoReadPaused
                                        ? Icons.play_arrow
                                        : Icons.pause,
                                    size: 17,
                                  ),
                                  label: Text(
                                    _autoReadPaused
                                        ? l10n.readerAutoReadResume
                                        : l10n.readerAutoReadPause,
                                  ),
                                ),
                                TextButton(
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () => _stopAutoRead(),
                                  child: Text(l10n.readerAutoReadExit),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Floating Audiobook listen-along control pill when active.
                  if (audioController != null &&
                      audioState != null &&
                      audioState.bookId == book.id &&
                      (audioState.hasActiveSession ||
                          audioState.status == AudioPlaybackStatus.error))
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: _chromeVisible ? _bottomChromeHeight + 14 : 32,
                      child: Center(
                        child: MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.15,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: palette.surface,
                              border: Border.all(color: palette.border),
                              borderRadius: BorderRadius.circular(
                                DesignTokens.radiusPill,
                              ),
                            ),
                            child: Wrap(
                              spacing: 4,
                              runSpacing: 2,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: audioState.isPlaying
                                      ? l10n.audioMiniPauseTooltip
                                      : l10n.audioMiniPlayTooltip,
                                  icon:
                                      (audioState.isBuffering ||
                                          audioState.isPreparing)
                                      ? SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: palette.accent,
                                          ),
                                        )
                                      : Icon(
                                          audioState.isPlaying
                                              ? Icons.pause_rounded
                                              : Icons.play_arrow_rounded,
                                          color: palette.accent,
                                        ),
                                  onPressed: () =>
                                      audioController.togglePlayPause(),
                                ),
                                ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(
                                    '${audioState.playbackRate.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '').replaceFirst(RegExp(r'\.$'), '.0')}x',
                                  ),
                                  onPressed: () => showAudioSpeedSheet(context),
                                ),
                                ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  showCheckmark: false,
                                  label: Text(l10n.audioLanguageMandarin),
                                  selected:
                                      audioState.speechLanguage ==
                                      AudioSpeechLanguage.mandarin,
                                  onSelected: (_) =>
                                      audioController.setSpeechLanguage(
                                        AudioSpeechLanguage.mandarin,
                                      ),
                                ),
                                ChoiceChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                  showCheckmark: false,
                                  label: Text(l10n.audioLanguageCantonese),
                                  selected:
                                      audioState.speechLanguage ==
                                      AudioSpeechLanguage.cantonese,
                                  onSelected: (_) =>
                                      audioController.setSpeechLanguage(
                                        AudioSpeechLanguage.cantonese,
                                      ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: l10n.audioStageCastButton,
                                  icon: Icon(
                                    Icons.record_voice_over_outlined,
                                    size: 19,
                                    color: palette.text,
                                  ),
                                  onPressed: () => showAudioVoiceCastSheet(
                                    context,
                                    book: book,
                                    chapterIndex: safeChapterIndex,
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: l10n.audioStageSleepButton,
                                  icon: Icon(
                                    audioState.sleepTimerMode !=
                                            SleepTimerMode.off
                                        ? Icons.bedtime_rounded
                                        : Icons.bedtime_outlined,
                                    size: 19,
                                    color:
                                        audioState.sleepTimerMode !=
                                            SleepTimerMode.off
                                        ? palette.accent
                                        : palette.text,
                                  ),
                                  onPressed: () =>
                                      showAudioSleepTimerSheet(context),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: l10n.readerAudioStopTooltip,
                                  icon: Icon(
                                    Icons.stop_circle_outlined,
                                    size: 19,
                                    color: palette.text,
                                  ),
                                  onPressed: () => audioController.stop(),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Live chapter scrubber preview toast pill while dragging.
                  if (scrubbingChapterIdx != null)
                    Positioned(
                      left: 24,
                      right: 24,
                      bottom: _bottomChromeHeight + 18,
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: palette.surface,
                            border: Border.all(color: palette.border),
                            borderRadius: BorderRadius.circular(
                              DesignTokens.radiusPill,
                            ),
                          ),
                          child: Text(
                            l10n.readerScrubberChapterPreview(
                              scrubbingChapterIdx + 1,
                              book.chapters.length,
                              _displayText(
                                book.chapters[scrubbingChapterIdx].title,
                                settings.readerScriptMode,
                              ),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.text,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Auto-hiding Top AppBar Overlay
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: RepaintBoundary(
                      child: IgnorePointer(
                        ignoring: !_chromeVisible,
                        child: AnimatedSlide(
                          offset: _chromeVisible
                              ? Offset.zero
                              : const Offset(0, -1),
                          duration: animDuration,
                          curve: DesignTokens.motionCurve,
                          child: AnimatedOpacity(
                            opacity: _chromeVisible ? 1.0 : 0.0,
                            duration: animDuration,
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.3,
                              child: Container(
                                height: _topChromeHeight,
                                decoration: BoxDecoration(
                                  color: palette.surface,
                                  border: Border(
                                    bottom: BorderSide(color: palette.border),
                                  ),
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                ),
                                child: Row(
                                  children: [
                                    IconButton(
                                      tooltip: MaterialLocalizations.of(context)
                                          .backButtonTooltip,
                                      icon: Icon(
                                        Icons.arrow_back_ios_new,
                                        size: 18,
                                        color: palette.text,
                                      ),
                                      onPressed: () =>
                                          Navigator.of(context).pop(),
                                    ),
                                    Expanded(
                                      child: Text(
                                        displayChapterTitle,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: palette.text,
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: l10n.readerSearchTooltip,
                                      icon: Icon(
                                        Icons.search,
                                        size: 21,
                                        color: palette.text,
                                      ),
                                      onPressed: () => _showSearchSheet(book),
                                    ),
                                    IconButton(
                                      tooltip: isBookmarked
                                          ? l10n.readerBookmarkRemoveTooltip
                                          : l10n.readerBookmarkAddTooltip,
                                      icon: Icon(
                                        isBookmarked
                                            ? Icons.bookmark
                                            : Icons.bookmark_border,
                                        size: 21,
                                        color: isBookmarked
                                            ? palette.accent
                                            : palette.text,
                                      ),
                                      onPressed: () => _handleToggleBookmark(
                                        chapter,
                                        settings.readerFlowMode,
                                      ),
                                    ),
                                    IconButton(
                                      tooltip:
                                          l10n.readerOrganizeChapterTooltip,
                                      icon: Icon(
                                        Icons.auto_fix_high_outlined,
                                        size: 20,
                                        color: palette.text,
                                      ),
                                      onPressed: () =>
                                          _handleOrganizeCurrentChapter(
                                            book,
                                            safeChapterIndex,
                                          ),
                                    ),
                                    IconButton(
                                      tooltip: l10n.readerNoteTooltip,
                                      icon: Icon(
                                        Icons.edit_note_outlined,
                                        size: 22,
                                        color: palette.text,
                                      ),
                                      onPressed: () => _handleAddNote(
                                        chapter,
                                        settings.readerFlowMode,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Auto-hiding Bottom Chapter & Action Panel Overlay
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
                    child: RepaintBoundary(
                      child: IgnorePointer(
                        ignoring: !_chromeVisible,
                        child: AnimatedSlide(
                          offset: _chromeVisible
                              ? Offset.zero
                              : const Offset(0, 1),
                          duration: animDuration,
                          curve: DesignTokens.motionCurve,
                          child: AnimatedOpacity(
                            opacity: _chromeVisible ? 1.0 : 0.0,
                            duration: animDuration,
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.2,
                              child: Container(
                                height: _bottomChromeHeight,
                                decoration: BoxDecoration(
                                  color: palette.surface,
                                  border: Border(
                                    top: BorderSide(color: palette.border),
                                  ),
                                ),
                                padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                                child: Column(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    // Row 1: Prev Chapter | Scrubber/Status | Next Chapter
                                    SizedBox(
                                      height: 40,
                                      child: Row(
                                        children: [
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed: safeChapterIndex > 0
                                                ? () => _jumpToLocation(
                                                    book,
                                                    safeChapterIndex - 1,
                                                  )
                                                : null,
                                            child: Text(l10n.readerPrevChapter),
                                          ),
                                          Expanded(
                                            child: book.chapters.length > 1
                                                ? SliderTheme(
                                                    data: SliderTheme.of(context).copyWith(
                                                      trackHeight: 2.5,
                                                      thumbShape:
                                                          const RoundSliderThumbShape(
                                                            enabledThumbRadius:
                                                                6,
                                                          ),
                                                      overlayShape:
                                                          const RoundSliderOverlayShape(
                                                            overlayRadius: 14,
                                                          ),
                                                    ),
                                                    child: Slider(
                                                      value:
                                                          (_scrubberChapterValue ??
                                                                  safeChapterIndex
                                                                      .toDouble())
                                                              .clamp(
                                                                0.0,
                                                                (book.chapters.length -
                                                                        1)
                                                                    .toDouble(),
                                                              ),
                                                      min: 0,
                                                      max:
                                                          (book
                                                                      .chapters
                                                                      .length -
                                                                  1)
                                                              .toDouble(),
                                                      // Never render thousands of tick circles on multi-thousand-chapter books!
                                                      divisions:
                                                          book
                                                                  .chapters
                                                                  .length <=
                                                              100
                                                          ? book
                                                                    .chapters
                                                                    .length -
                                                                1
                                                          : null,
                                                      activeColor:
                                                          palette.accent,
                                                      inactiveColor:
                                                          palette.border,
                                                      onChanged: (val) {
                                                        setState(
                                                          () =>
                                                              _scrubberChapterValue =
                                                                  val,
                                                        );
                                                      },
                                                      onChangeEnd: (val) {
                                                        final target = val
                                                            .round()
                                                            .clamp(
                                                              0,
                                                              book
                                                                      .chapters
                                                                      .length -
                                                                  1,
                                                            );
                                                        setState(
                                                          () =>
                                                              _scrubberChapterValue =
                                                                  null,
                                                        );
                                                        _jumpToLocation(
                                                          book,
                                                          target,
                                                        );
                                                      },
                                                    ),
                                                  )
                                                : const SizedBox.shrink(),
                                          ),
                                          TextButton(
                                            style: TextButton.styleFrom(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                  ),
                                              minimumSize: Size.zero,
                                              tapTargetSize:
                                                  MaterialTapTargetSize
                                                      .shrinkWrap,
                                            ),
                                            onPressed:
                                                safeChapterIndex <
                                                    book.chapters.length - 1
                                                ? () => _jumpToLocation(
                                                    book,
                                                    safeChapterIndex + 1,
                                                  )
                                                : null,
                                            child: Text(l10n.readerNextChapter),
                                          ),
                                        ],
                                      ),
                                    ),
                                    // Row 2: TOC | Auto-Read | Footer Status | Day/Night | Settings
                                    SizedBox(
                                      height: 44,
                                      child: Row(
                                        children: [
                                          IconButton(
                                            tooltip: l10n.readerTocTooltip,
                                            icon: Icon(
                                              Icons.list,
                                              color: palette.text,
                                            ),
                                            onPressed: () =>
                                                _showNavigationSheet(book),
                                          ),
                                          if (settings.readerAutoReadEnabled ||
                                              _autoReadActive)
                                            IconButton(
                                              tooltip: _autoReadActive
                                                  ? l10n.readerAutoReadStopTooltip
                                                  : l10n.readerAutoReadTooltip,
                                              icon: Icon(
                                                _autoReadActive
                                                    ? Icons.stop_circle_outlined
                                                    : Icons.play_circle_outline,
                                                size: 20,
                                                color: _autoReadActive
                                                    ? palette.accent
                                                    : palette.text,
                                              ),
                                              onPressed: _autoReadActive
                                                  ? () => _stopAutoRead()
                                                  : _startAutoRead,
                                            ),
                                          Expanded(
                                            child: Text(
                                              settings.readerFlowMode ==
                                                      ReaderFlowMode.scrolled
                                                  ? '${safeChapterIndex + 1}/${book.chapters.length} · ${(chapterFraction * 100).round()}%'
                                                  : l10n.readerFooterStatus(
                                                      safeChapterIndex + 1,
                                                      book.chapters.length,
                                                      _cachedPages.isEmpty
                                                          ? 0
                                                          : _currentPageIndex +
                                                                1,
                                                      _cachedPages.length,
                                                    ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                color: palette.secondaryText,
                                                fontSize: 12,
                                                fontFeatures: const [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ),
                                          if (audioController != null)
                                            IconButton(
                                              tooltip: l10n.readerListenTooltip,
                                              icon: Icon(
                                                isAudioActive
                                                    ? Icons.headphones_rounded
                                                    : Icons.headphones_outlined,
                                                size: 20,
                                                color: isAudioActive
                                                    ? palette.accent
                                                    : palette.text,
                                              ),
                                              onPressed: () =>
                                                  _toggleReaderListening(
                                                    book: book,
                                                    safeChapterIndex:
                                                        safeChapterIndex,
                                                    chapter: chapter,
                                                    settings: settings,
                                                    audioController:
                                                        audioController,
                                                  ),
                                            ),
                                          IconButton(
                                            tooltip:
                                                l10n.readerNightToggleTooltip,
                                            icon: Icon(
                                              settings.readerTheme ==
                                                      ReaderTheme.night
                                                  ? Icons.light_mode_outlined
                                                  : Icons.dark_mode_outlined,
                                              size: 20,
                                              color: palette.text,
                                            ),
                                            onPressed: () =>
                                                _toggleDayNightTheme(settings),
                                          ),
                                          IconButton(
                                            tooltip: l10n.readerSettingsTooltip,
                                            icon: Icon(
                                              Icons.settings_outlined,
                                              size: 21,
                                              color: palette.text,
                                            ),
                                            onPressed: _showSettingsSheet,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
            ),
          ),
          // Full-screen eye-care brightness dimming overlay covering safe areas
          // (status bar / home indicator) and top/bottom reader chrome uniformly.
          if (settings.readerBrightnessDim > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: ColoredBox(
                  color: Colors.black.withValues(
                    alpha: settings.readerBrightnessDim,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<({String text, int startOffset})> _ensureScrollParagraphs(
    Chapter chapter,
    ReaderScriptMode scriptMode,
  ) {
    final key =
        '${chapter.id}|${identityHashCode(chapter.content)}|${chapter.content.length}|${scriptMode.name}';
    if (_scrollParagraphsKey == key) {
      return _scrollParagraphs;
    }

    final content = _displayText(chapter.content, scriptMode);
    final items = <({String text, int startOffset})>[];
    var cursor = 0;
    final len = content.length;
    while (cursor < len) {
      while (cursor < len && content.codeUnitAt(cursor) == 0x0A) {
        cursor++;
      }
      if (cursor >= len) {
        break;
      }
      final nextBreak = content.indexOf('\n', cursor);
      final end = nextBreak == -1 ? len : nextBreak;
      final segment = content.substring(cursor, end);
      if (segment.trim().isNotEmpty) {
        items.add((text: segment, startOffset: cursor));
      }
      cursor = end + 1;
    }

    _scrollParagraphsKey = key;
    _scrollParagraphs = items;
    return items;
  }

  Widget _buildPaginatedReader({
    required Book book,
    required List<BookNote> chapterNotes,
    required double horizontalMargin,
    required double maxWidth,
    required TextStyle textStyle,
    required ReaderPalette palette,
    required AppSettings settings,
    required AppLocalizations l10n,
    int? activeSpeechStart,
    int? activeSpeechEnd,
  }) {
    if (_cachedPages.isEmpty) {
      return Center(
        child: Text(
          l10n.readerEmptyChapter,
          style: TextStyle(color: palette.secondaryText),
        ),
      );
    }

    final pageController = _pageController;
    final textAlign = _textAlignFor(settings.readerTextAlign);
    final paragraphSpacing = settings.readerParagraphSpacing;

    return NotificationListener<OverscrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.axis == Axis.horizontal) {
          _handleOverscrollChapterSwipe(book, notification.overscroll);
        }
        return false;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTapUp: (details) => _handlePageTap(book, settings, details, maxWidth),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.0,
          child: PageView.builder(
            key: ValueKey(_cachedKey),
            controller: pageController,
            itemCount: _cachedPages.length,
            onPageChanged: (index) => _onPageChanged(book, index),
            itemBuilder: (_, index) {
              final page = _cachedPages[index];
              final Widget bodyWidget;
              if (paragraphSpacing > 0 && page.text.contains('\n')) {
                final paras = splitPageParagraphs(page.text);
                bodyWidget = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < paras.length; i++)
                      Padding(
                        padding: EdgeInsets.only(
                          bottom: i == paras.length - 1 ? 0 : paragraphSpacing,
                        ),
                        child: Text.rich(
                          _buildHighlightedTextSpan(
                            text: paras[i].text,
                            baseCharOffset:
                                page.startCharOffset + paras[i].localOffset,
                            chapterNotes: chapterNotes,
                            baseStyle: textStyle,
                            readerTheme: settings.readerTheme,
                            activeSpeechStart: activeSpeechStart,
                            activeSpeechEnd: activeSpeechEnd,
                            activeSpeechColor: palette.accent.withValues(
                              alpha: 0.22,
                            ),
                          ),
                          textAlign: textAlign,
                        ),
                      ),
                  ],
                );
              } else {
                bodyWidget = Text.rich(
                  _buildHighlightedTextSpan(
                    text: page.text,
                    baseCharOffset: page.startCharOffset,
                    chapterNotes: chapterNotes,
                    baseStyle: textStyle,
                    readerTheme: settings.readerTheme,
                    activeSpeechStart: activeSpeechStart,
                    activeSpeechEnd: activeSpeechEnd,
                    activeSpeechColor: palette.accent.withValues(alpha: 0.22),
                  ),
                  textAlign: textAlign,
                );
              }

              final pageContent = RepaintBoundary(
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: horizontalMargin,
                    vertical: 12,
                  ),
                  child: Align(alignment: Alignment.topLeft, child: bodyWidget),
                ),
              );

              if (pageController == null) {
                return pageContent;
              }
              return ReaderPageTurnTransformer(
                controller: pageController,
                pageIndex: index,
                viewportWidth: maxWidth,
                effect: settings.readerPageTurnEffect,
                palette: palette,
                child: pageContent,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildScrolledReader({
    required Book book,
    required Chapter chapter,
    required int safeChapterIndex,
    required List<BookNote> chapterNotes,
    required double horizontalMargin,
    required TextStyle textStyle,
    required ReaderPalette palette,
    required AppSettings settings,
    required AppLocalizations l10n,
    int? activeSpeechStart,
    int? activeSpeechEnd,
  }) {
    if (chapter.content.trim().isEmpty) {
      return Center(
        child: Text(
          l10n.readerEmptyChapter,
          style: TextStyle(color: palette.secondaryText),
        ),
      );
    }

    final hasNext = safeChapterIndex < book.chapters.length - 1;
    final paragraphs = _ensureScrollParagraphs(
      chapter,
      settings.readerScriptMode,
    );
    final textAlign = _textAlignFor(settings.readerTextAlign);
    final displayTitle = _displayText(chapter.title, settings.readerScriptMode);

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollUpdateNotification &&
            notification.metrics.maxScrollExtent > 0) {
          final frac =
              (notification.metrics.pixels /
                      notification.metrics.maxScrollExtent)
                  .clamp(0.0, 1.0);
          final approxOffset = (frac * chapter.content.length).round();
          if ((frac - _scrollChapterFraction).abs() >= 0.02) {
            setState(() {
              _scrollChapterFraction = frac;
              _anchorCharOffset = approxOffset;
            });
            _readerController?.saveProgress(
              chapterIndex: safeChapterIndex,
              charOffset: approxOffset,
              percent: (safeChapterIndex + frac) / book.chapters.length,
            );
          }
        }
        return false;
      },
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => setState(() => _chromeVisible = !_chromeVisible),
        child: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.0,
          child: ListView.builder(
            controller: _verticalScrollController,
            padding: EdgeInsets.fromLTRB(
              horizontalMargin,
              16,
              horizontalMargin,
              48,
            ),
            // Index 0 = title, 1..N = paragraphs, N+1 = footer next-chapter button.
            itemCount: paragraphs.length + 2,
            itemBuilder: (_, index) {
              if (index == 0) {
                return Padding(
                  padding: const EdgeInsets.only(bottom: 18),
                  child: Text(
                    displayTitle,
                    style: textStyle.copyWith(
                      fontSize: settings.readerFontSize + 3,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                );
              }
              if (index == paragraphs.length + 1) {
                return Padding(
                  padding: const EdgeInsets.only(top: 28),
                  child: Column(
                    children: [
                      Divider(color: palette.border),
                      const SizedBox(height: 16),
                      Center(
                        child: hasNext
                            ? FilledButton.tonalIcon(
                                onPressed: () =>
                                    _jumpToLocation(book, safeChapterIndex + 1),
                                icon: const Icon(Icons.arrow_forward, size: 18),
                                label: Text(
                                  l10n.readerScrolledNextChapter(
                                    _displayText(
                                      book.chapters[safeChapterIndex + 1].title,
                                      settings.readerScriptMode,
                                    ),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              )
                            : Text(
                                l10n.readerScrolledEndOfBook,
                                style: TextStyle(
                                  color: palette.secondaryText,
                                  fontSize: 13,
                                ),
                              ),
                      ),
                    ],
                  ),
                );
              }

              final para = paragraphs[index - 1];
              final paraText = settings.readerFirstLineIndent
                  ? _applyFirstLineIndent(para.text)
                  : para.text;
              final indentDelta = paraText.length - para.text.length;
              return Padding(
                padding: EdgeInsets.only(
                  bottom: settings.readerParagraphSpacing,
                ),
                child: Text.rich(
                  _buildHighlightedTextSpan(
                    text: paraText,
                    baseCharOffset: para.startOffset - indentDelta,
                    chapterNotes: chapterNotes,
                    baseStyle: textStyle,
                    readerTheme: settings.readerTheme,
                    activeSpeechStart: activeSpeechStart,
                    activeSpeechEnd: activeSpeechEnd,
                    activeSpeechColor: palette.accent.withValues(alpha: 0.22),
                  ),
                  textAlign: textAlign,
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
