import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/design_tokens.dart';
import '../../app/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/book.dart';
import '../../domain/models/paginated_page.dart';
import '../../l10n/app_localizations.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import 'pagination/text_painter_paginator.dart';
import 'reader_settings_sheet.dart';

/// Immersive paginated book reader featuring:
/// - Smooth theme color morphing (宣紙 / 古籍 / 松煙)
/// - Tap-center auto-hiding top/bottom chrome for distraction-free reading
/// - Tap-left / tap-right smooth animated page turning in addition to swipe
/// - Viewport-only text-scale clamping so app chrome stays accessibility-friendly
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
  static const double _bottomChromeHeight = 52.0;

  late int _chapterIndex;
  late int _anchorCharOffset;
  int _currentPageIndex = 0;
  bool _chromeVisible = true;

  ReaderSessionController? _readerController;
  PageController? _pageController;
  String? _cachedKey;
  List<PaginatedPage> _cachedPages = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _chapterIndex = widget.initialChapterIndex;
    _anchorCharOffset = widget.initialCharOffset;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _readerController = context.read<ReaderSessionController>();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(_readerController?.flushProgress());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController?.dispose();
    _pageController = null;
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
        '${chapter.id}|${width.round()}x${height.round()}|'
        '${settings.readerFontSize}|${settings.readerLineHeight}|'
        '${settings.readerFont.name}|${settings.readerTheme.name}';
    if (_cachedKey == key) {
      return;
    }

    final style = readerTextStyleFor(settings, palette);
    final pages = paginateChapterWithTextPainter(
      text: chapter.content,
      width: width,
      height: height,
      style: style,
    );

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

  void _jumpToChapter(
    Book book,
    int nextIndex, {
    bool startAtLastPage = false,
  }) {
    final clamped = nextIndex.clamp(0, book.chapters.length - 1);
    if (clamped == _chapterIndex) {
      return;
    }
    final targetContent = book.chapters[clamped].content;
    final targetOffset = startAtLastPage && targetContent.isNotEmpty
        ? targetContent.length - 1
        : 0;
    setState(() {
      _chapterIndex = clamped;
      _anchorCharOffset = targetOffset;
      _currentPageIndex = 0;
      _cachedKey = null;
      _cachedPages = const [];
    });
    _readerController?.saveProgress(
      chapterIndex: clamped,
      charOffset: targetOffset,
      percent:
          (clamped + (startAtLastPage ? 0.99 : 0.0)) / book.chapters.length,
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
        _jumpToChapter(book, _chapterIndex - 1, startAtLastPage: true);
      }
    } else if (dx > viewportWidth * 0.72) {
      if (_currentPageIndex < _cachedPages.length - 1) {
        _pageController?.nextPage(
          duration: turnDuration,
          curve: DesignTokens.motionCurve,
        );
      } else if (_chapterIndex < book.chapters.length - 1) {
        _jumpToChapter(book, _chapterIndex + 1);
      }
    } else {
      setState(() => _chromeVisible = !_chromeVisible);
    }
  }

  void _showTocSheet(Book book, AppLocalizations l10n) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.65,
          maxChildSize: 0.9,
          builder: (_, scrollController) {
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    l10n.readerTocHeader(book.chapters.length),
                    style: Theme.of(sheetContext).textTheme.titleMedium,
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    controller: scrollController,
                    itemCount: book.chapters.length,
                    itemBuilder: (_, index) {
                      final chapter = book.chapters[index];
                      final selected = index == _chapterIndex;
                      return ListTile(
                        selected: selected,
                        title: Text(chapter.title),
                        trailing: selected ? const Icon(Icons.check) : null,
                        onTap: () {
                          Navigator.of(sheetContext).pop();
                          _jumpToChapter(book, index);
                        },
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  void _showSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ReaderSettingsSheet(),
    );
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

    return Scaffold(
      backgroundColor: palette.background,
      body: AnimatedContainer(
        duration: animDuration,
        curve: DesignTokens.motionCurve,
        color: palette.background,
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final pageWidth = (constraints.maxWidth - 44).clamp(
                80.0,
                double.infinity,
              );
              final viewportHeight =
                  constraints.maxHeight -
                  _topChromeHeight -
                  _progressStripHeight -
                  _bottomChromeHeight;
              final pageHeight = (viewportHeight - 24).clamp(
                80.0,
                double.infinity,
              );

              _ensurePaginated(
                chapter: chapter,
                width: pageWidth,
                height: pageHeight,
                settings: settings,
                palette: palette,
              );

              final chapterFraction = _cachedPages.isEmpty
                  ? 0.0
                  : (_currentPageIndex + 1) / _cachedPages.length;
              final overallProgress =
                  (safeChapterIndex + chapterFraction) / book.chapters.length;

              return Stack(
                children: [
                  // Main paginated book canvas (always occupies full readable area).
                  Positioned.fill(
                    child: Column(
                      children: [
                        // Subtle chapter header reserve so text never collides with top chrome.
                        const SizedBox(height: _topChromeHeight),
                        Expanded(
                          child: _cachedPages.isEmpty
                              ? Center(
                                  child: Text(
                                    l10n.readerEmptyChapter,
                                    style: TextStyle(
                                      color: palette.secondaryText,
                                    ),
                                  ),
                                )
                              : GestureDetector(
                                  behavior: HitTestBehavior.translucent,
                                  onTapUp: (details) => _handlePageTap(
                                    book,
                                    details,
                                    constraints.maxWidth,
                                  ),
                                  child: MediaQuery.withClampedTextScaling(
                                    maxScaleFactor: 1.0,
                                    child: PageView.builder(
                                      key: ValueKey(_cachedKey),
                                      controller: _pageController,
                                      itemCount: _cachedPages.length,
                                      onPageChanged: (index) =>
                                          _onPageChanged(book, index),
                                      itemBuilder: (_, index) {
                                        final page = _cachedPages[index];
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 22,
                                            vertical: 12,
                                          ),
                                          child: Align(
                                            alignment: Alignment.topLeft,
                                            child: Text(
                                              page.text,
                                              style: textStyle,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ),
                        ),
                        // Fixed-height persistent progress hairline.
                        SizedBox(
                          height: _progressStripHeight,
                          child: MediaQuery.withClampedTextScaling(
                            maxScaleFactor: 1.3,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 22,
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

                  // Auto-hiding Top AppBar Overlay
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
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
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: l10n.readerTocTooltip,
                                    icon: Icon(Icons.list, color: palette.text),
                                    onPressed: () => _showTocSheet(book, l10n),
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
                          ),
                        ),
                      ),
                    ),
                  ),

                  // Auto-hiding Bottom Chapter Controls Overlay
                  Positioned(
                    bottom: 0,
                    left: 0,
                    right: 0,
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
                            maxScaleFactor: 1.25,
                            child: Container(
                              height: _bottomChromeHeight,
                              decoration: BoxDecoration(
                                color: palette.surface,
                                border: Border(
                                  top: BorderSide(color: palette.border),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              child: Row(
                                children: [
                                  TextButton(
                                    onPressed: safeChapterIndex > 0
                                        ? () => _jumpToChapter(
                                            book,
                                            safeChapterIndex - 1,
                                          )
                                        : null,
                                    child: Text(l10n.readerPrevChapter),
                                  ),
                                  Expanded(
                                    child: Text(
                                      l10n.readerFooterStatus(
                                        safeChapterIndex + 1,
                                        book.chapters.length,
                                        _cachedPages.isEmpty
                                            ? 0
                                            : _currentPageIndex + 1,
                                        _cachedPages.length,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: palette.secondaryText,
                                        fontSize: 12.5,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed:
                                        safeChapterIndex <
                                            book.chapters.length - 1
                                        ? () => _jumpToChapter(
                                            book,
                                            safeChapterIndex + 1,
                                          )
                                        : null,
                                    child: Text(l10n.readerNextChapter),
                                  ),
                                ],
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
}
