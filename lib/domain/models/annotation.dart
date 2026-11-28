import 'package:meta/meta.dart';

import 'book.dart';

/// Eastern ink-wash palette options for user highlights and reading notes.
enum HighlightColor {
  vermilion,
  celadon,
  amber;

  static HighlightColor fromName(String? value) {
    return switch (value) {
      'celadon' => HighlightColor.celadon,
      'amber' => HighlightColor.amber,
      _ => HighlightColor.vermilion,
    };
  }
}

/// A saved reading position inside a book (like Apple Books / Kindle / WeRead
/// bookmarks), anchored deterministically by `(chapterIndex, charOffset)`.
@immutable
class Bookmark {
  const Bookmark({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.charOffset,
    required this.chapterTitle,
    required this.excerpt,
    required this.createdAt,
  });

  final String id;
  final String bookId;
  final int chapterIndex;
  final int charOffset;
  final String chapterTitle;
  final String excerpt;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'bookId': bookId,
    'chapterIndex': chapterIndex,
    'charOffset': charOffset,
    'chapterTitle': chapterTitle,
    'excerpt': excerpt,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  factory Bookmark.fromJson(Map<String, dynamic> json) {
    return Bookmark(
      id: (json['id'] as String?) ?? '',
      bookId: (json['bookId'] as String?) ?? '',
      chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
      charOffset: (json['charOffset'] as num?)?.toInt() ?? 0,
      chapterTitle: (json['chapterTitle'] as String?) ?? '',
      excerpt: (json['excerpt'] as String?) ?? '',
      createdAt:
          DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

/// A user-saved quote highlight and optional reading note anchored to exact
/// character offsets `[startOffset, endOffset)` inside a chapter.
@immutable
class BookNote {
  const BookNote({
    required this.id,
    required this.bookId,
    required this.chapterIndex,
    required this.startOffset,
    required this.endOffset,
    required this.chapterTitle,
    required this.quote,
    this.note = '',
    this.color = HighlightColor.vermilion,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String bookId;
  final int chapterIndex;
  final int startOffset;
  final int endOffset;
  final String chapterTitle;
  final String quote;
  final String note;
  final HighlightColor color;
  final DateTime createdAt;
  final DateTime updatedAt;

  BookNote copyWith({
    String? note,
    HighlightColor? color,
    DateTime? updatedAt,
  }) {
    return BookNote(
      id: id,
      bookId: bookId,
      chapterIndex: chapterIndex,
      startOffset: startOffset,
      endOffset: endOffset,
      chapterTitle: chapterTitle,
      quote: quote,
      note: note ?? this.note,
      color: color ?? this.color,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'bookId': bookId,
    'chapterIndex': chapterIndex,
    'startOffset': startOffset,
    'endOffset': endOffset,
    'chapterTitle': chapterTitle,
    'quote': quote,
    'note': note,
    'color': color.name,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  factory BookNote.fromJson(Map<String, dynamic> json) {
    final created =
        DateTime.tryParse((json['createdAt'] as String?) ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return BookNote(
      id: (json['id'] as String?) ?? '',
      bookId: (json['bookId'] as String?) ?? '',
      chapterIndex: (json['chapterIndex'] as num?)?.toInt() ?? 0,
      startOffset: (json['startOffset'] as num?)?.toInt() ?? 0,
      endOffset: (json['endOffset'] as num?)?.toInt() ?? 0,
      chapterTitle: (json['chapterTitle'] as String?) ?? '',
      quote: (json['quote'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      color: HighlightColor.fromName(json['color'] as String?),
      createdAt: created,
      updatedAt:
          DateTime.tryParse((json['updatedAt'] as String?) ?? '') ?? created,
    );
  }
}

/// Aggregated local annotations (bookmarks + highlights/notes) for a single book.
@immutable
class BookAnnotations {
  BookAnnotations({
    required this.bookId,
    List<Bookmark> bookmarks = const [],
    List<BookNote> notes = const [],
  }) : bookmarks = List<Bookmark>.unmodifiable(bookmarks),
       notes = List<BookNote>.unmodifiable(notes);

  final String bookId;
  final List<Bookmark> bookmarks;
  final List<BookNote> notes;

  bool get isEmpty => bookmarks.isEmpty && notes.isEmpty;

  BookAnnotations copyWith({List<Bookmark>? bookmarks, List<BookNote>? notes}) {
    return BookAnnotations(
      bookId: bookId,
      bookmarks: bookmarks ?? this.bookmarks,
      notes: notes ?? this.notes,
    );
  }

  /// Renders all highlights, notes, and bookmarks for [book] as a clean,
  /// shareable Markdown study sheet (inspired by WeRead / Kindle note export).
  String exportAsMarkdown(Book book, {bool preferTraditional = true}) {
    final buf = StringBuffer();
    buf.writeln('# 《${book.title}》');
    buf.writeln(
      preferTraditional
          ? '- 作者：${book.author}\n- 來源：${book.sourceName}'
          : '- 作者：${book.author}\n- 来源：${book.sourceName}',
    );
    buf.writeln();

    if (notes.isNotEmpty) {
      buf.writeln(preferTraditional ? '## 畫線摘錄與筆記' : '## 划线摘录与笔记');
      buf.writeln();
      final sortedNotes = List<BookNote>.from(notes)
        ..sort((a, b) {
          final ch = a.chapterIndex.compareTo(b.chapterIndex);
          return ch != 0 ? ch : a.startOffset.compareTo(b.startOffset);
        });
      for (final item in sortedNotes) {
        buf.writeln('### ${item.chapterTitle}');
        buf.writeln('> ${item.quote.replaceAll('\n', '\n> ')}');
        if (item.note.trim().isNotEmpty) {
          buf.writeln();
          buf.writeln(
            preferTraditional
                ? '筆記：${item.note.trim()}'
                : '笔记：${item.note.trim()}',
          );
        }
        buf.writeln();
      }
    }

    if (bookmarks.isNotEmpty) {
      buf.writeln(preferTraditional ? '## 書籤' : '## 书签');
      buf.writeln();
      final sortedBookmarks = List<Bookmark>.from(bookmarks)
        ..sort((a, b) {
          final ch = a.chapterIndex.compareTo(b.chapterIndex);
          return ch != 0 ? ch : a.charOffset.compareTo(b.charOffset);
        });
      for (final bm in sortedBookmarks) {
        final preview = bm.excerpt.trim().isEmpty
            ? ''
            : ' — ${bm.excerpt.trim()}';
        buf.writeln('- **${bm.chapterTitle}**$preview');
      }
      buf.writeln();
    }

    return buf.toString().trimRight();
  }

  Map<String, dynamic> toJson() => {
    'bookId': bookId,
    'bookmarks': [for (final b in bookmarks) b.toJson()],
    'notes': [for (final n in notes) n.toJson()],
  };

  factory BookAnnotations.fromJson(Map<String, dynamic> json) {
    final rawBookmarks = (json['bookmarks'] as List<dynamic>?) ?? const [];
    final rawNotes = (json['notes'] as List<dynamic>?) ?? const [];
    return BookAnnotations(
      bookId: (json['bookId'] as String?) ?? '',
      bookmarks: [
        for (final entry in rawBookmarks)
          if (entry is Map<String, dynamic>) Bookmark.fromJson(entry),
      ],
      notes: [
        for (final entry in rawNotes)
          if (entry is Map<String, dynamic>) BookNote.fromJson(entry),
      ],
    );
  }
}
