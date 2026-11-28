import '../models/book.dart';

/// Deterministic pure Dart chapter splitter tuned for Traditional & Simplified
/// Chinese fiction as well as classic English public-domain texts.
class Chapterizer {
  const Chapterizer._();

  static const int defaultChunkSize = 6000;
  static const int _maxHeadingLineLength = 60;

  static final RegExp _headingPattern = RegExp(
    r'^(?:'
    r'第[零〇一二三四五六七八九十百千萬万兩两0-9０-９]{1,10}\s*[章回節节卷篇部集](?:\s+.*)?'
    r'|(?:序章|楔子|前言|序言|引子|尾聲|尾声|後記|后记|番外(?:\s*[一二三四五六七八九十0-9]*)?)(?:\s+.*)?'
    r'|(?:chapter|part|book|section)\s+(?:[0-9]+|[ivxlcdm]+)(?:[:.\s-]+.*)?'
    r'|(?:prologue|epilogue)(?:[:.\s-]+.*)?'
    r')$',
    caseSensitive: false,
  );

  /// Splits normalized plain [text] into non-empty [Chapter]s.
  static List<Chapter> split(
    String text, {
    String fallbackTitle = '正文',
    String prefaceTitle = '序言',
    String partTitlePrefix = '第',
    String partTitleSuffix = '部分',
    int chunkSize = defaultChunkSize,
  }) {
    final normalized = text
        .replaceAll('\r\n', '\n')
        .replaceAll('\r', '\n')
        .trim();
    if (normalized.isEmpty) {
      throw const FormatException('Cannot chapterize empty text');
    }

    final lines = normalized.split('\n');
    final headingIndices = <int>[];
    for (var i = 0; i < lines.length; i++) {
      final candidate = lines[i].trim();
      if (_isHeadingLine(candidate)) {
        headingIndices.add(i);
      }
    }

    if (headingIndices.length >= 2) {
      final chapters = <Chapter>[];

      // Preserve leading text before the first heading as a Preface chapter.
      if (headingIndices.first > 0) {
        final prefaceBody = _joinNormalized(
          lines.sublist(0, headingIndices.first),
        );
        if (prefaceBody.isNotEmpty) {
          chapters.add(
            Chapter(
              id: 'ch-${chapters.length + 1}',
              title: prefaceTitle,
              content: prefaceBody,
            ),
          );
        }
      }

      for (var i = 0; i < headingIndices.length; i++) {
        final startLine = headingIndices[i];
        final endLine = i + 1 < headingIndices.length
            ? headingIndices[i + 1]
            : lines.length;
        final heading = lines[startLine].trim();
        final body = _joinNormalized(lines.sublist(startLine + 1, endLine));
        if (body.isEmpty) {
          continue;
        }
        if (body.length > _maxSingleChapterChars) {
          final pieces = _sliceOversizedText(body, _oversizedChapterSliceChars);
          for (var p = 0; p < pieces.length; p++) {
            chapters.add(
              Chapter(
                id: 'ch-${chapters.length + 1}',
                title: pieces.length == 1 ? heading : '$heading (${p + 1})',
                content: pieces[p],
              ),
            );
          }
        } else {
          chapters.add(
            Chapter(
              id: 'ch-${chapters.length + 1}',
              title: heading,
              content: body,
            ),
          );
        }
      }

      if (chapters.isNotEmpty) {
        return chapters;
      }
    }

    return _splitByParagraphChunks(
      normalized,
      fallbackTitle: fallbackTitle,
      partTitlePrefix: partTitlePrefix,
      partTitleSuffix: partTitleSuffix,
      chunkSize: chunkSize,
    );
  }

  static const int _maxSingleChapterChars = 40000;
  static const int _oversizedChapterSliceChars = 15000;

  static bool _isHeadingLine(String line) {
    if (line.isEmpty || line.length > _maxHeadingLineLength) {
      return false;
    }
    // Reject lines wrapped in quotation marks (dialogue mentioning "第一章").
    if (line.startsWith('「') ||
        line.startsWith('『') ||
        line.startsWith('“') ||
        line.startsWith('"')) {
      return false;
    }
    return _headingPattern.hasMatch(line);
  }

  static List<Chapter> _splitByParagraphChunks(
    String normalized, {
    required String fallbackTitle,
    required String partTitlePrefix,
    required String partTitleSuffix,
    required int chunkSize,
  }) {
    final rawParagraphs = normalized
        .split(RegExp(r'\n{2,}'))
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();

    // If a huge TXT file uses single `\n` without blank lines, split oversized
    // blocks along single newlines / sentence boundaries so no single chapter
    // ever holds megabytes of unpaginated text.
    final paragraphs = <String>[];
    for (final p in rawParagraphs) {
      if (p.length <= chunkSize) {
        paragraphs.add(p);
      } else {
        paragraphs.addAll(_sliceOversizedText(p, chunkSize));
      }
    }

    if (paragraphs.isEmpty) {
      return [Chapter(id: 'ch-1', title: fallbackTitle, content: normalized)];
    }

    final chunks = <String>[];
    final current = StringBuffer();

    for (final paragraph in paragraphs) {
      if (current.isNotEmpty &&
          current.length + paragraph.length + 2 > chunkSize) {
        chunks.add(current.toString());
        current.clear();
      }
      if (current.isNotEmpty) {
        current.write('\n\n');
      }
      current.write(paragraph);
    }
    if (current.isNotEmpty) {
      chunks.add(current.toString());
    }

    if (chunks.length == 1) {
      return [Chapter(id: 'ch-1', title: fallbackTitle, content: chunks.first)];
    }

    return [
      for (var i = 0; i < chunks.length; i++)
        Chapter(
          id: 'ch-${i + 1}',
          title: '$partTitlePrefix ${i + 1} $partTitleSuffix',
          content: chunks[i],
        ),
    ];
  }

  static List<String> _sliceOversizedText(String text, int maxLen) {
    final out = <String>[];
    final lines = text.split('\n');
    final buf = StringBuffer();

    void flush() {
      final s = buf.toString().trim();
      if (s.isNotEmpty) {
        out.add(s);
      }
      buf.clear();
    }

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) {
        continue;
      }
      if (line.length > maxLen) {
        flush();
        var start = 0;
        while (start < line.length) {
          final end = (start + maxLen).clamp(0, line.length);
          var splitAt = end;
          if (end < line.length) {
            final window = line.substring(start, end);
            final lastBreak = window.lastIndexOf(RegExp(r'[。！？!?；;]'));
            if (lastBreak > maxLen ~/ 2) {
              splitAt = start + lastBreak + 1;
            }
          }
          final piece = line.substring(start, splitAt).trim();
          if (piece.isNotEmpty) {
            out.add(piece);
          }
          start = splitAt;
        }
        continue;
      }
      if (buf.isNotEmpty && buf.length + line.length + 1 > maxLen) {
        flush();
      }
      if (buf.isNotEmpty) {
        buf.write('\n');
      }
      buf.write(line);
    }
    flush();
    return out;
  }

  static String _joinNormalized(List<String> lines) {
    final joined = lines.join('\n').trim();
    if (joined.isEmpty) {
      return '';
    }
    return joined.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  }
}
