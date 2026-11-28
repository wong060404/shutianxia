import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/design_tokens.dart';
import '../../app/theme.dart';
import '../../app/widgets/editorial_art.dart';
import '../../core/locale_preference.dart';
import '../../domain/models/annotation.dart';
import '../../domain/models/book.dart';
import '../../domain/services/book_search_engine.dart';
import '../../l10n/app_localizations.dart';
import '../../state/locale_controller.dart';
import '../../state/reader_session_controller.dart';

/// 3-tab reader navigation sheet: searchable Table of Contents, Bookmarks,
/// and Highlights & Notes with one-tap Markdown export.
class ReaderNavigationSheet extends StatefulWidget {
  const ReaderNavigationSheet({
    super.key,
    required this.book,
    required this.currentChapterIndex,
    required this.onJumpToLocation,
    this.initialTabIndex = 0,
  });

  final Book book;
  final int currentChapterIndex;
  final void Function(int chapterIndex, int charOffset) onJumpToLocation;
  final int initialTabIndex;

  @override
  State<ReaderNavigationSheet> createState() => _ReaderNavigationSheetState();
}

class _ReaderNavigationSheetState extends State<ReaderNavigationSheet> {
  final TextEditingController _tocFilterController = TextEditingController();
  String _tocFilter = '';

  @override
  void dispose() {
    _tocFilterController.dispose();
    super.dispose();
  }

  Future<void> _exportNotes(BuildContext context, BookAnnotations data) async {
    final preferTraditional =
        context.read<LocaleController>().preference !=
        AppLocalePreference.zhHans;
    final markdown = data.exportAsMarkdown(
      widget.book,
      preferTraditional: preferTraditional,
    );
    final renderBox = context.findRenderObject() as RenderBox?;
    final origin = renderBox == null
        ? const Rect.fromLTWH(0, 0, 1, 1)
        : renderBox.localToGlobal(Offset.zero) & renderBox.size;

    await SharePlus.instance.share(
      ShareParams(
        text: markdown,
        subject: '《${widget.book.title}》讀書筆記',
        sharePositionOrigin: origin,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final annotations = context
        .select<ReaderSessionController, BookAnnotations>(
          (c) => c.annotationsFor(widget.book.id),
        );

    final filteredChapters = <(int index, Chapter chapter)>[];
    final lowerFilter = _tocFilter.trim().toLowerCase();
    for (var i = 0; i < widget.book.chapters.length; i++) {
      final ch = widget.book.chapters[i];
      if (lowerFilter.isEmpty || ch.title.toLowerCase().contains(lowerFilter)) {
        filteredChapters.add((i, ch));
      }
    }

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.72,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (sheetContext, scrollController) {
        return DefaultTabController(
          length: 3,
          initialIndex: widget.initialTabIndex.clamp(0, 2),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10, bottom: 4),
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: scheme.outline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(
                  children: [
                    const VermilionSealDot(size: 7),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        l10n.readerTocHeader(widget.book.chapters.length),
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              TabBar(
                tabs: [
                  Tab(text: l10n.readerNavTabToc),
                  Tab(
                    text:
                        '${l10n.readerNavTabBookmarks} (${annotations.bookmarks.length})',
                  ),
                  Tab(
                    text:
                        '${l10n.readerNavTabNotes} (${annotations.notes.length})',
                  ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    // Tab 1: Searchable Table of Contents
                    Column(
                      children: [
                        if (widget.book.chapters.length > 8)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                            child: TextField(
                              controller: _tocFilterController,
                              decoration: InputDecoration(
                                hintText: l10n.readerTocSearchHint,
                                prefixIcon: const Icon(Icons.search, size: 19),
                                isDense: true,
                                suffixIcon: _tocFilter.isEmpty
                                    ? null
                                    : IconButton(
                                        icon: const Icon(Icons.clear, size: 18),
                                        onPressed: () {
                                          _tocFilterController.clear();
                                          setState(() => _tocFilter = '');
                                        },
                                      ),
                              ),
                              onChanged: (v) => setState(() => _tocFilter = v),
                            ),
                          ),
                        Expanded(
                          child: ListView.builder(
                            controller: scrollController,
                            itemCount: filteredChapters.length,
                            itemBuilder: (_, idx) {
                              final entry = filteredChapters[idx];
                              final chapterIndex = entry.$1;
                              final chapter = entry.$2;
                              final selected =
                                  chapterIndex == widget.currentChapterIndex;
                              return ListTile(
                                selected: selected,
                                title: Text(
                                  chapter.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                trailing: selected
                                    ? const Icon(Icons.check, size: 18)
                                    : null,
                                onTap: () {
                                  Navigator.of(sheetContext).pop();
                                  widget.onJumpToLocation(chapterIndex, 0);
                                },
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                    // Tab 2: Bookmarks
                    annotations.bookmarks.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                l10n.readerBookmarksEmpty,
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(12),
                            itemCount: annotations.bookmarks.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, idx) {
                              final bm = annotations.bookmarks[idx];
                              return Card(
                                child: ListTile(
                                  leading: Icon(
                                    Icons.bookmark,
                                    color: scheme.primary,
                                  ),
                                  title: Text(
                                    bm.chapterTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: bm.excerpt.isEmpty
                                      ? null
                                      : Text(
                                          bm.excerpt,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                  trailing: IconButton(
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      size: 20,
                                    ),
                                    onPressed: () {
                                      context
                                          .read<ReaderSessionController>()
                                          .removeBookmark(
                                            bm.id,
                                            bookId: widget.book.id,
                                          );
                                    },
                                  ),
                                  onTap: () {
                                    Navigator.of(sheetContext).pop();
                                    widget.onJumpToLocation(
                                      bm.chapterIndex,
                                      bm.charOffset,
                                    );
                                  },
                                ),
                              );
                            },
                          ),
                    // Tab 3: Highlights & Notes + Markdown export
                    Column(
                      children: [
                        if (!annotations.isEmpty)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                            child: SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                onPressed: () =>
                                    _exportNotes(context, annotations),
                                icon: const Icon(Icons.ios_share, size: 18),
                                label: Text(l10n.readerNotesExportAction),
                              ),
                            ),
                          ),
                        Expanded(
                          child: annotations.notes.isEmpty
                              ? Center(
                                  child: Padding(
                                    padding: const EdgeInsets.all(24),
                                    child: Text(
                                      l10n.readerNotesEmpty,
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                )
                              : ListView.separated(
                                  padding: const EdgeInsets.all(12),
                                  itemCount: annotations.notes.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 8),
                                  itemBuilder: (_, idx) {
                                    final item = annotations.notes[idx];
                                    final accent = highlightAccentFor(
                                      item.color,
                                      isNight: isDark,
                                    );
                                    return Card(
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(
                                          DesignTokens.radiusCard,
                                        ),
                                        onTap: () {
                                          Navigator.of(sheetContext).pop();
                                          widget.onJumpToLocation(
                                            item.chapterIndex,
                                            item.startOffset,
                                          );
                                        },
                                        child: Padding(
                                          padding: const EdgeInsets.all(12),
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Container(
                                                    width: 10,
                                                    height: 10,
                                                    decoration: BoxDecoration(
                                                      color: accent,
                                                      shape: BoxShape.circle,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      item.chapterTitle,
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: theme
                                                          .textTheme
                                                          .bodySmall,
                                                    ),
                                                  ),
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    icon: const Icon(
                                                      Icons.delete_outline,
                                                      size: 18,
                                                    ),
                                                    onPressed: () {
                                                      context
                                                          .read<
                                                            ReaderSessionController
                                                          >()
                                                          .removeNote(
                                                            item.id,
                                                            bookId:
                                                                widget.book.id,
                                                          );
                                                    },
                                                  ),
                                                ],
                                              ),
                                              Container(
                                                margin: const EdgeInsets.only(
                                                  top: 4,
                                                ),
                                                padding: const EdgeInsets.only(
                                                  left: 10,
                                                ),
                                                decoration: BoxDecoration(
                                                  border: Border(
                                                    left: BorderSide(
                                                      color: accent,
                                                      width: 3,
                                                    ),
                                                  ),
                                                ),
                                                child: Text(
                                                  item.quote,
                                                  maxLines: 3,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: theme
                                                      .textTheme
                                                      .bodyMedium,
                                                ),
                                              ),
                                              if (item.note
                                                  .trim()
                                                  .isNotEmpty) ...[
                                                const SizedBox(height: 8),
                                                Text(
                                                  item.note.trim(),
                                                  style: theme
                                                      .textTheme
                                                      .bodySmall
                                                      ?.copyWith(
                                                        color: scheme.onSurface,
                                                      ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Offline full-text in-book search bottom sheet powered by [BookSearchEngine].
class InBookSearchSheet extends StatefulWidget {
  const InBookSearchSheet({
    super.key,
    required this.book,
    required this.onJumpToMatch,
  });

  final Book book;
  final void Function(int chapterIndex, int charOffset) onJumpToMatch;

  @override
  State<InBookSearchSheet> createState() => _InBookSearchSheetState();
}

class _InBookSearchSheetState extends State<InBookSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  String _query = '';
  List<InBookSearchMatch> _matches = const [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _runSearch(String input) {
    final trimmed = input.trim();
    setState(() {
      _query = trimmed;
      _matches = trimmed.isEmpty
          ? const []
          : BookSearchEngine.search(widget.book, trimmed);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.92,
      minChildSize: 0.45,
      builder: (sheetContext, scrollController) {
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 6),
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  const VermilionSealDot(size: 7),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.readerInBookSearchTitle,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _controller,
                autofocus: false,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: l10n.readerInBookSearchHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear, size: 18),
                          onPressed: () {
                            _controller.clear();
                            _runSearch('');
                          },
                        ),
                ),
                onChanged: _runSearch,
                onSubmitted: _runSearch,
              ),
            ),
            if (_query.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    l10n.readerInBookSearchCount(_matches.length),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            const Divider(height: 1),
            Expanded(
              child: _query.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.readerInBookSearchPrompt,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : _matches.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          l10n.readerInBookSearchNoMatches,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.all(12),
                      itemCount: _matches.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final m = _matches[idx];
                        final before = m.snippet.substring(
                          0,
                          m.matchStartInSnippet,
                        );
                        final hit = m.snippet.substring(
                          m.matchStartInSnippet,
                          m.matchEndInSnippet,
                        );
                        final after = m.snippet.substring(m.matchEndInSnippet);

                        return Card(
                          child: ListTile(
                            title: Text(
                              m.chapterTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                            subtitle: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: RichText(
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                text: TextSpan(
                                  style: theme.textTheme.bodyMedium,
                                  children: [
                                    TextSpan(text: before),
                                    TextSpan(
                                      text: hit,
                                      style: TextStyle(
                                        color: scheme.primary,
                                        fontWeight: FontWeight.w700,
                                        backgroundColor:
                                            scheme.primaryContainer,
                                      ),
                                    ),
                                    TextSpan(text: after),
                                  ],
                                ),
                              ),
                            ),
                            onTap: () {
                              Navigator.of(sheetContext).pop();
                              widget.onJumpToMatch(
                                m.chapterIndex,
                                m.charOffset,
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Dialog for creating a highlight quote & personal reading note with classic
/// ink-wash color selection.
class AddNoteDialog extends StatefulWidget {
  const AddNoteDialog({
    super.key,
    required this.initialQuote,
    this.initialColor = HighlightColor.vermilion,
  });

  final String initialQuote;
  final HighlightColor initialColor;

  @override
  State<AddNoteDialog> createState() => _AddNoteDialogState();
}

class _AddNoteDialogState extends State<AddNoteDialog> {
  late final TextEditingController _quoteController;
  final TextEditingController _noteController = TextEditingController();
  late HighlightColor _color;

  @override
  void initState() {
    super.initState();
    _quoteController = TextEditingController(text: widget.initialQuote);
    _color = widget.initialColor;
  }

  @override
  void dispose() {
    _quoteController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    String labelFor(HighlightColor c) => switch (c) {
      HighlightColor.vermilion => l10n.readerNoteColorVermilion,
      HighlightColor.celadon => l10n.readerNoteColorCeladon,
      HighlightColor.amber => l10n.readerNoteColorAmber,
    };

    return AlertDialog(
      title: Text(l10n.readerAddNoteTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _quoteController,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.readerNoteQuoteLabel),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 3,
              decoration: InputDecoration(labelText: l10n.readerNoteInputLabel),
            ),
            const SizedBox(height: 12),
            Text(l10n.readerNoteColorLabel, style: theme.textTheme.bodySmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final option in HighlightColor.values)
                  ChoiceChip(
                    avatar: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: highlightAccentFor(option, isNight: isDark),
                        shape: BoxShape.circle,
                      ),
                    ),
                    label: Text(labelFor(option)),
                    selected: _color == option,
                    onSelected: (_) => setState(() => _color = option),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(l10n.actionCancel),
        ),
        FilledButton(
          onPressed: () {
            final quote = _quoteController.text.trim();
            if (quote.isEmpty) {
              return;
            }
            Navigator.of(context).pop((
              quote: quote,
              note: _noteController.text.trim(),
              color: _color,
            ));
          },
          child: Text(l10n.readerNoteSave),
        ),
      ],
    );
  }
}
