import 'package:meta/meta.dart';

import '../models/book.dart';

/// A single full-text search hit inside a [Book] chapter, carrying exact
/// character offsets for direct reader navigation and highlighted context.
@immutable
class InBookSearchMatch {
  const InBookSearchMatch({
    required this.chapterIndex,
    required this.chapterTitle,
    required this.charOffset,
    required this.matchLength,
    required this.snippet,
    required this.matchStartInSnippet,
    required this.matchEndInSnippet,
  });

  final int chapterIndex;
  final String chapterTitle;
  final int charOffset;
  final int matchLength;
  final String snippet;
  final int matchStartInSnippet;
  final int matchEndInSnippet;
}

/// Fast, 100% offline Pure Dart full-text search engine across all chapters of
/// a [Book] (benchmarked against WeRead / Kindle / Apple Books in-book search).
class BookSearchEngine {
  const BookSearchEngine._();

  static const int _contextRadius = 28;

  static List<InBookSearchMatch> search(
    Book book,
    String rawQuery, {
    int maxResults = 120,
  }) {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      return const [];
    }
    final needle = query.toLowerCase();
    final matches = <InBookSearchMatch>[];

    for (var chIdx = 0; chIdx < book.chapters.length; chIdx++) {
      final chapter = book.chapters[chIdx];
      final content = chapter.content;
      if (content.isEmpty) {
        continue;
      }
      final lower = content.toLowerCase();
      var startPos = 0;

      while (startPos <= lower.length - needle.length) {
        final hit = lower.indexOf(needle, startPos);
        if (hit == -1) {
          break;
        }

        final windowStart = (hit - _contextRadius).clamp(0, content.length);
        final windowEnd = (hit + needle.length + _contextRadius).clamp(
          0,
          content.length,
        );
        final prefix = windowStart > 0 ? '…' : '';
        final suffix = windowEnd < content.length ? '…' : '';

        final rawWindow = content
            .substring(windowStart, windowEnd)
            .replaceAll(RegExp(r'[\r\n]+'), ' ');
        final snippet = '$prefix$rawWindow$suffix';
        final relStart = prefix.length + (hit - windowStart);
        final relEnd = (relStart + needle.length).clamp(0, snippet.length);

        matches.add(
          InBookSearchMatch(
            chapterIndex: chIdx,
            chapterTitle: chapter.title,
            charOffset: hit,
            matchLength: needle.length,
            snippet: snippet,
            matchStartInSnippet: relStart,
            matchEndInSnippet: relEnd,
          ),
        );

        if (matches.length >= maxResults) {
          return List<InBookSearchMatch>.unmodifiable(matches);
        }
        startPos = hit + needle.length;
      }
    }

    return List<InBookSearchMatch>.unmodifiable(matches);
  }
}
