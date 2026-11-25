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
  late int _chapterIndex;
  late int _anchorCharOffset;
  int _currentPageIndex = 0;
  bool _chromeVisible = true;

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
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive) {
      unawaited(context.read<ReaderSessionController>().flushProgress());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pageController?.dispose();
    final reader = _maybeReadReader();
    if (reader != null) {
      unawaited(reader.flushProgress());
    }
    super.dispose();
  }

  ReaderSessionController? _maybeReadReader() {
    try {
      return context.read<ReaderSessionController>();
    } catch (_) {
      return null;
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
    _pageController?.dispose();
    _pageController = PageController(initialPage: restoredIndex);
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

    context.read<ReaderSessionController>().saveProgress(
      chapterIndex: _chapterIndex,
      charOffset: page.startCharOffset,
      percent: overallPercent,
    );
  }

  void _jumpToChapter(Book book, int nextIndex) {
    final clamped = nextIndex.clamp(0, book.chapters.length - 1);
    if (clamped == _chapterIndex) {
      return;
    }
    setState(() {
      _chapterIndex = clamped;
      _anchorCharOffset = 0;
      _currentPageIndex = 0;
      _cachedKey = null;
    });
    context.read<ReaderSessionController>().saveProgress(
      chapterIndex: clamped,
      charOffset: 0,
      percent: clamped / book.chapters.length,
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
        _jumpToChapter(book, _chapterIndex - 1);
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
    final chapterFraction = _cachedPages.isEmpty
        ? 0.0
        : (_currentPageIndex + 1) / _cachedPages.length;
    final overallProgress =
        (safeChapterIndex + chapterFraction) / book.chapters.length;

    return Scaffold(
      backgroundColor: palette.background,
      body: AnimatedContainer(
        duration: animDuration,
        curve: DesignTokens.motionCurve,
        color: palette.background,
        child: SafeArea(
          child: Stack(
            children: [
              // Main paginated book canvas (always occupies full readable area).
              Positioned.fill(
                child: Column(
                  children: [
                    // Subtle chapter header reserve so text never collides with top chrome.
                    const SizedBox(height: 52),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final pageWidth = (constraints.maxWidth - 44).clamp(
                            80.0,
                            double.infinity,
                          );
                          final pageHeight = (constraints.maxHeight - 24).clamp(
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
                            onTapUp: (details) => _handlePageTap(
                              book,
                              details,
                              constraints.maxWidth,
                            ),
                            child: MediaQuery.withClampedTextScaling(
                              maxScaleFactor: 1.0,
                              child: PageView.builder(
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
                                      child: Text(page.text, style: textStyle),
                                    ),
                                  );
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    // Subtle persistent progress hairline + bottom chrome space.
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 22,
                        vertical: 4,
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
                    const SizedBox(height: 52),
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
                    offset: _chromeVisible ? Offset.zero : const Offset(0, -1),
                    duration: animDuration,
                    curve: DesignTokens.motionCurve,
                    child: AnimatedOpacity(
                      opacity: _chromeVisible ? 1.0 : 0.0,
                      duration: animDuration,
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          border: Border(
                            bottom: BorderSide(color: palette.border),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Row(
                          children: [
                            IconButton(
                              icon: Icon(
                                Icons.arrow_back_ios_new,
                                size: 18,
                                color: palette.text,
                              ),
                              onPressed: () => Navigator.of(context).pop(),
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

              // Auto-hiding Bottom Chapter Controls Overlay
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: IgnorePointer(
                  ignoring: !_chromeVisible,
                  child: AnimatedSlide(
                    offset: _chromeVisible ? Offset.zero : const Offset(0, 1),
                    duration: animDuration,
                    curve: DesignTokens.motionCurve,
                    child: AnimatedOpacity(
                      opacity: _chromeVisible ? 1.0 : 0.0,
                      duration: animDuration,
                      child: Container(
                        height: 52,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          border: Border(
                            top: BorderSide(color: palette.border),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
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
                                  safeChapterIndex < book.chapters.length - 1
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
            ],
          ),
        ),
      ),
    );
  }
}
