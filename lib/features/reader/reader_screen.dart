import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/theme.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/annotation.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/book.dart';
import '../../domain/models/paginated_page.dart';
import '../../l10n/app_localizations.dart';
import '../../state/book_organize_controller.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import 'pagination/text_painter_paginator.dart';
import 'reader_settings_sheet.dart';
import 'reader_sheets.dart';

/// Flagship immersive book reader featuring:
/// - Four WCAG AAA Eastern palettes (宣紙 / 古籍 / 竹青 / 松煙) + night dimming veil
/// - Dual reading modes: horizontal paginated pages & continuous vertical scroll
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

  Timer? _readingTimer;
  DateTime _lastTickAt = DateTime.now();
  bool _appResumed = true;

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
    _recordElapsedReading(notify: false);
    WidgetsBinding.instance.removeObserver(this);
    _pageController?.dispose();
    _pageController = null;
    _verticalScrollController.dispose();
    unawaited(_readerController?.flushProgress());
    super.dispose();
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
        '${settings.readerFont.name}|${settings.readerTheme.name}|'
        '${settings.readerMarginPreset.name}';
    if (_cachedKey == key) {
      return;
    }

    var pages = _chapterPagesCache.remove(key);
    if (pages == null) {
      final style = readerTextStyleFor(settings, palette);
      pages = paginateChapterWithTextPainter(
        text: chapter.content,
        width: width,
        height: height,
        style: style,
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

  void _handlePageTap(Book book, TapUpDetails details, double viewportWidth) {
    final dx = details.localPosition.dx;
    final disableMotion = MediaQuery.of(context).disableAnimations;
    final turnDuration = disableMotion
        ? const Duration(milliseconds: 1)
        : DesignTokens.motionStandard;

    if (dx < viewportWidth * 0.28) {
      if (_currentPageIndex > 0) {
        _pageController?.previousPage(
          duration: turnDuration,
          curve: DesignTokens.motionCurve,
        );
      } else if (_chapterIndex > 0) {
        _jumpToLocation(book, _chapterIndex - 1, startAtLastPage: true);
      }
    } else if (dx > viewportWidth * 0.72) {
      if (_currentPageIndex < _cachedPages.length - 1) {
        _pageController?.nextPage(
          duration: turnDuration,
          curve: DesignTokens.motionCurve,
        );
      } else if (_chapterIndex < book.chapters.length - 1) {
        _jumpToLocation(book, _chapterIndex + 1);
      }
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
      builder: (_) => const ReaderSettingsSheet(),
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

  /// Renders page or chapter text with translucent ink-wash highlight spans
  /// for every saved [BookNote] overlapping `[baseCharOffset, baseCharOffset + text.length)`.
  TextSpan _buildHighlightedTextSpan({
    required String text,
    required int baseCharOffset,
    required List<BookNote> chapterNotes,
    required TextStyle baseStyle,
    required ReaderTheme readerTheme,
  }) {
    if (text.isEmpty || chapterNotes.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }

    final pageEnd = baseCharOffset + text.length;
    final overlapping =
        chapterNotes
            .where(
              (n) => n.endOffset > baseCharOffset && n.startOffset < pageEnd,
            )
            .toList()
          ..sort((a, b) => a.startOffset.compareTo(b.startOffset));

    if (overlapping.isEmpty) {
      return TextSpan(text: text, style: baseStyle);
    }

    final spans = <InlineSpan>[];
    var cursor = 0;

    for (final note in overlapping) {
      final relStart = (note.startOffset - baseCharOffset).clamp(
        0,
        text.length,
      );
      final relEnd = (note.endOffset - baseCharOffset).clamp(0, text.length);
      if (relEnd <= cursor) {
        continue;
      }
      final effectiveStart = relStart < cursor ? cursor : relStart;
      if (effectiveStart > cursor) {
        spans.add(TextSpan(text: text.substring(cursor, effectiveStart)));
      }
      if (relEnd > effectiveStart) {
        spans.add(
          TextSpan(
            text: text.substring(effectiveStart, relEnd),
            style: TextStyle(
              backgroundColor: highlightTintFor(note.color, readerTheme),
            ),
          ),
        );
      }
      cursor = relEnd;
    }

    if (cursor < text.length) {
      spans.add(TextSpan(text: text.substring(cursor)));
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

    if (book == null || book.id != widget.bookId) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.readerTitleFallback)),
        body: Center(child: Text(l10n.readerBookNotFound)),
      );
    }

    final safeChapterIndex = _chapterIndex.clamp(0, book.chapters.length - 1);
    final chapter = book.chapters[safeChapterIndex];
    final palette = readerPaletteFor(settings.readerTheme);
    final textStyle = readerTextStyleFor(settings, palette);
    final horizontalMargin = settings.readerMarginPreset.horizontalPadding;
    final chapterNotes = annotations.notes
        .where((n) => n.chapterIndex == safeChapterIndex)
        .toList();

    return Scaffold(
      backgroundColor: palette.background,
      body: AnimatedContainer(
        duration: animDuration,
        curve: DesignTokens.motionCurve,
        color: palette.background,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pageWidth = (constraints.maxWidth - horizontalMargin * 2)
                  .clamp(80.0, double.infinity);
              final viewportHeight =
                  constraints.maxHeight -
                  _topChromeHeight -
                  _progressStripHeight -
                  _bottomChromeHeight;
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

              return Stack(
                children: [
                  // Main book canvas (paginated PageView OR continuous vertical scroll).
                  Positioned.fill(
                    child: Column(
                      children: [
                        const SizedBox(height: _topChromeHeight),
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
                                ),
                        ),
                        // Fixed-height persistent reading progress hairline.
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
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(2),
                                      child: LinearProgressIndicator(
                                        value: overallProgress.clamp(0.0, 1.0),
                                        minHeight: 2.5,
                                        color: palette.accent,
                                        backgroundColor: palette.border,
                                      ),
                                    ),
                                  ),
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
                        const SizedBox(height: _bottomChromeHeight),
                      ],
                    ),
                  ),

                  // Optional eye-care night dimming overlay (never captures touch).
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
                              book.chapters[scrubbingChapterIdx].title,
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
                                        chapter.title,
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
                                    // Row 2: TOC | Footer Status | Day/Night | Settings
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
                                              Icons.text_fields,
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
    );
  }

  List<({String text, int startOffset})> _ensureScrollParagraphs(
    Chapter chapter,
  ) {
    final key =
        '${chapter.id}|${identityHashCode(chapter.content)}|${chapter.content.length}';
    if (_scrollParagraphsKey == key) {
      return _scrollParagraphs;
    }

    final content = chapter.content;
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
  }) {
    if (_cachedPages.isEmpty) {
      return Center(
        child: Text(
          l10n.readerEmptyChapter,
          style: TextStyle(color: palette.secondaryText),
        ),
      );
    }

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapUp: (details) => _handlePageTap(book, details, maxWidth),
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.0,
        child: PageView.builder(
          key: ValueKey(_cachedKey),
          controller: _pageController,
          itemCount: _cachedPages.length,
          onPageChanged: (index) => _onPageChanged(book, index),
          itemBuilder: (_, index) {
            final page = _cachedPages[index];
            return RepaintBoundary(
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalMargin,
                  vertical: 12,
                ),
                child: Align(
                  alignment: Alignment.topLeft,
                  child: Text.rich(
                    _buildHighlightedTextSpan(
                      text: page.text,
                      baseCharOffset: page.startCharOffset,
                      chapterNotes: chapterNotes,
                      baseStyle: textStyle,
                      readerTheme: settings.readerTheme,
                    ),
                  ),
                ),
              ),
            );
          },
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
    final paragraphs = _ensureScrollParagraphs(chapter);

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
                    chapter.title,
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
                                    book.chapters[safeChapterIndex + 1].title,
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
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text.rich(
                  _buildHighlightedTextSpan(
                    text: para.text,
                    baseCharOffset: para.startOffset,
                    chapterNotes: chapterNotes,
                    baseStyle: textStyle,
                    readerTheme: settings.readerTheme,
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
