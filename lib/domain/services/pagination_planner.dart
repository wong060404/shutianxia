import '../models/paginated_page.dart';

/// Pure Dart measurement contract implemented by Presentation (`TextPainter`)
/// in production and by lightweight fakes in unit tests.
///
/// Keeping this abstraction in Domain preserves a 100% Flutter-free Domain
/// layer while allowing deterministic pagination testing.
abstract interface class TextMeasurer {
  /// Returns true if [candidate] fits inside the active page viewport.
  bool fits(String candidate);
}

/// Pure Dart pagination algorithm using binary search, UTF-16 surrogate pair
/// protection, and natural paragraph/sentence boundary breaks.
class PaginationPlanner {
  const PaginationPlanner._();

  static const Set<String> _sentenceTerminators = {
    '。',
    '！',
    '？',
    '；',
    '…',
    '.',
    '!',
    '?',
    ';',
  };

  static const Set<String> _closingPunctuation = {
    '」',
    '』',
    '”',
    '’',
    '》',
    '）',
    ')',
    '"',
    "'",
  };

  static List<PaginatedPage> paginate(
    String text, {
    required TextMeasurer measurer,
  }) {
    if (text.isEmpty) {
      return const [];
    }

    final pages = <PaginatedPage>[];
    var offset = 0;
    final totalLength = text.length;
    var estimatedPageLen = 320;

    while (offset < totalLength) {
      // Skip leading blank newlines at the top of subsequent pages.
      while (offset < totalLength && text.codeUnitAt(offset) == 0x0A) {
        offset++;
      }
      if (offset >= totalLength) {
        break;
      }

      final maxFitEnd = _findMaxFittingEnd(
        text,
        offset,
        measurer,
        estimatedPageLen: estimatedPageLen,
      );
      final pageEnd = maxFitEnd == totalLength
          ? totalLength
          : _refineBoundary(text, offset, maxFitEnd);

      final slice = text.substring(offset, pageEnd);
      pages.add(
        PaginatedPage(
          text: slice,
          startCharOffset: offset,
          endCharOffset: pageEnd,
        ),
      );
      if (maxFitEnd < totalLength) {
        final measuredLen = maxFitEnd - offset;
        if (measuredLen > 16) {
          estimatedPageLen = measuredLen;
        }
      }
      offset = pageEnd;
    }

    return pages;
  }

  /// Finds the exact largest end offset that fits in the viewport using
  /// adaptive galloping search seeded by [estimatedPageLen], avoiding measuring
  /// multi-thousand-character remainders on every page.
  static int _findMaxFittingEnd(
    String text,
    int start,
    TextMeasurer measurer, {
    required int estimatedPageLen,
  }) {
    final total = text.length;
    final remaining = total - start;
    if (remaining <= 1) {
      return total;
    }

    // Fast path when remaining text is reasonably close to a single page.
    final quickLimit = (estimatedPageLen * 2).clamp(64, 4096);
    if (remaining <= quickLimit &&
        measurer.fits(text.substring(start, total))) {
      return total;
    }

    final probeLen = remaining <= 16
        ? remaining
        : estimatedPageLen.clamp(16, remaining);
    var probeEnd = _adjustSurrogateBoundary(text, start, start + probeLen);
    if (probeEnd <= start) {
      probeEnd = _nextSafeCharEnd(text, start);
    }

    int low;
    int high;
    int best;

    if (measurer.fits(text.substring(start, probeEnd))) {
      best = probeEnd;
      low = _nextSafeCharEnd(text, probeEnd);
      if (probeEnd >= total) {
        return total;
      }
      // Gallop upward until we find an upper bound that overflows.
      var step = (probeLen >> 2).clamp(16, 512);
      high = total;
      while (true) {
        final nextEnd = _adjustSurrogateBoundary(
          text,
          start,
          (best + step).clamp(low, total),
        );
        if (nextEnd <= best) {
          high = total;
          break;
        }
        if (measurer.fits(text.substring(start, nextEnd))) {
          best = nextEnd;
          low = _nextSafeCharEnd(text, nextEnd);
          if (nextEnd >= total) {
            return total;
          }
          step <<= 1;
        } else {
          high = _prevSafeCharEnd(text, nextEnd);
          break;
        }
      }
    } else {
      // Gallop downward until we find a lower bound that fits.
      high = _prevSafeCharEnd(text, probeEnd);
      best = _nextSafeCharEnd(text, start);
      low = best;
      var curLen = probeLen >> 1;
      while (curLen >= 8) {
        final nextEnd = _adjustSurrogateBoundary(text, start, start + curLen);
        if (nextEnd <= start) {
          break;
        }
        if (measurer.fits(text.substring(start, nextEnd))) {
          best = nextEnd;
          low = _nextSafeCharEnd(text, nextEnd);
          break;
        }
        high = _prevSafeCharEnd(text, nextEnd);
        curLen >>= 1;
      }
    }

    // Tight binary search inside the small bracket [low, high].
    while (low <= high) {
      final mid = _adjustSurrogateBoundary(text, start, (low + high) >> 1);
      if (mid <= start) {
        break;
      }
      if (measurer.fits(text.substring(start, mid))) {
        best = mid;
        low = _nextSafeCharEnd(text, mid);
      } else {
        high = _prevSafeCharEnd(text, mid);
      }
    }

    return best > start ? best : _nextSafeCharEnd(text, start);
  }

  /// Looks within the final 30% of `[start, maxEnd)` for a clean paragraph or
  /// sentence boundary so pages avoid awkward half-sentence endings.
  static int _refineBoundary(String text, int start, int maxEnd) {
    final length = maxEnd - start;
    if (length <= 16) {
      return maxEnd;
    }
    final searchFloor = start + (length * 0.7).floor();

    // 1. Prefer paragraph boundary (`\n\n`).
    final paragraphBreak = text.lastIndexOf('\n\n', maxEnd - 1);
    if (paragraphBreak >= searchFloor && paragraphBreak > start) {
      return paragraphBreak + 2;
    }

    // 2. Prefer single newline boundary.
    final lineBreak = text.lastIndexOf('\n', maxEnd - 1);
    if (lineBreak >= searchFloor && lineBreak > start) {
      return lineBreak + 1;
    }

    // 3. Prefer sentence-ending punctuation (keeping trailing closing quote).
    for (var i = maxEnd - 1; i >= searchFloor; i--) {
      final ch = text[i];
      if (_sentenceTerminators.contains(ch)) {
        var cut = i + 1;
        while (cut < maxEnd && _closingPunctuation.contains(text[cut])) {
          cut++;
        }
        return _adjustSurrogateBoundary(text, start, cut);
      }
    }

    return _adjustSurrogateBoundary(text, start, maxEnd);
  }

  static bool _isHighSurrogate(int codeUnit) =>
      codeUnit >= 0xD800 && codeUnit <= 0xDBFF;

  static bool _isLowSurrogate(int codeUnit) =>
      codeUnit >= 0xDC00 && codeUnit <= 0xDFFF;

  static int _nextSafeCharEnd(String text, int index) {
    if (index >= text.length) {
      return text.length;
    }
    if (index + 1 < text.length &&
        _isHighSurrogate(text.codeUnitAt(index)) &&
        _isLowSurrogate(text.codeUnitAt(index + 1))) {
      return index + 2;
    }
    return index + 1;
  }

  static int _prevSafeCharEnd(String text, int index) {
    if (index <= 0) {
      return 0;
    }
    var prev = index - 1;
    if (prev > 0 &&
        _isLowSurrogate(text.codeUnitAt(prev)) &&
        _isHighSurrogate(text.codeUnitAt(prev - 1))) {
      prev--;
    }
    return prev;
  }

  /// Ensures [candidateEnd] never splits a UTF-16 surrogate pair.
  static int _adjustSurrogateBoundary(
    String text,
    int start,
    int candidateEnd,
  ) {
    if (candidateEnd <= start || candidateEnd >= text.length) {
      return candidateEnd;
    }
    if (_isHighSurrogate(text.codeUnitAt(candidateEnd - 1)) &&
        _isLowSurrogate(text.codeUnitAt(candidateEnd))) {
      return candidateEnd - 1 > start ? candidateEnd - 1 : candidateEnd + 1;
    }
    return candidateEnd;
  }
}
