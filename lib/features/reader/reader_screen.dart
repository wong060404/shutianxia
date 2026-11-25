import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../app/theme.dart';
import '../../domain/models/app_settings.dart';
import '../../domain/models/book.dart';
import '../../domain/models/paginated_page.dart';
import '../../l10n/app_localizations.dart';
import '../../state/reader_session_controller.dart';
import '../../state/settings_controller.dart';
import 'pagination/text_painter_paginator.dart';
import 'reader_settings_sheet.dart';

/// Paginated book reader anchored by `charOffset`, with page caching,
/// lifecycle progress flush, TOC navigation, and viewport-only text-scale
/// clamping for accessibility compliance.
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
      appBar: AppBar(
        backgroundColor: palette.surface,
        foregroundColor: palette.text,
        title: Text(
          chapter.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: l10n.readerTocTooltip,
            icon: const Icon(Icons.list),
            onPressed: () => _showTocSheet(book, l10n),
          ),
          IconButton(
            tooltip: l10n.readerSettingsTooltip,
            icon: const Icon(Icons.text_fields),
            onPressed: _showSettingsSheet,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final pageWidth = (constraints.maxWidth - 40).clamp(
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

                  // Accessibility rule: clamp system text scaling ONLY inside
                  // the paginated reader body viewport.
                  return MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.0,
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: _cachedPages.length,
                      onPageChanged: (index) => _onPageChanged(book, index),
                      itemBuilder: (_, index) {
                        final page = _cachedPages[index];
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 12,
                          ),
                          child: Align(
                            alignment: Alignment.topLeft,
                            child: Text(page.text, style: textStyle),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
            ),
            Container(
              color: palette.surface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  TextButton(
                    onPressed: safeChapterIndex > 0
                        ? () => _jumpToChapter(book, safeChapterIndex - 1)
                        : null,
                    child: Text(l10n.readerPrevChapter),
                  ),
                  Expanded(
                    child: Text(
                      l10n.readerFooterStatus(
                        safeChapterIndex + 1,
                        book.chapters.length,
                        _cachedPages.isEmpty ? 0 : _currentPageIndex + 1,
                        _cachedPages.length,
                      ),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: safeChapterIndex < book.chapters.length - 1
                        ? () => _jumpToChapter(book, safeChapterIndex + 1)
                        : null,
                    child: Text(l10n.readerNextChapter),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
