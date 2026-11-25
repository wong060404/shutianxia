/// Result of stripping Project Gutenberg boilerplate while preserving the
/// original license notice for legal compliance and BookPack export.
class BoilerplateExtractionResult {
  const BoilerplateExtractionResult({
    required this.cleanText,
    this.licenseNotice,
  });

  final String cleanText;
  final String? licenseNotice;
}

/// Normalizes line endings, strips invisible BOM/control noise, and compacts
/// excessive blank lines while preserving paragraph breaks (`\n\n`).
String normalizeBookText(String raw) {
  var text = raw.replaceAll('\uFEFF', '');
  text = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
  // Trim trailing whitespace on each line while preserving intentional indentation.
  final lines = text.split('\n').map((line) => line.trimRight()).toList();
  text = lines.join('\n');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}

final RegExp _pgStartMarker = RegExp(
  r'\*\*\*\s*START OF (?:THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\*\*\*',
  caseSensitive: false,
);

final RegExp _pgEndMarker = RegExp(
  r'\*\*\*\s*END OF (?:THE|THIS) PROJECT GUTENBERG EBOOK[^\n]*\*\*\*',
  caseSensitive: false,
);

/// Separates Project Gutenberg header/footer boilerplate from the readable body
/// AND preserves the removed header + footer inside [licenseNotice] so
/// BookPack export can remain compliant with Project Gutenberg's Trademark
/// License.
BoilerplateExtractionResult extractGutenbergBoilerplate(String rawText) {
  final normalized = normalizeBookText(rawText);
  final startMatch = _pgStartMarker.firstMatch(normalized);
  final endMatch = _pgEndMarker.firstMatch(normalized);

  if (startMatch == null && endMatch == null) {
    return BoilerplateExtractionResult(cleanText: normalized);
  }

  final bodyStart = startMatch?.end ?? 0;
  final bodyEnd = (endMatch != null && endMatch.start > bodyStart)
      ? endMatch.start
      : normalized.length;

  final noticeParts = <String>[];
  if (startMatch != null) {
    final header = normalized.substring(0, startMatch.end).trim();
    if (header.isNotEmpty) {
      noticeParts.add(header);
    }
  }
  if (endMatch != null && endMatch.start >= bodyStart) {
    final footer = normalized.substring(endMatch.start).trim();
    if (footer.isNotEmpty) {
      noticeParts.add(footer);
    }
  }

  final cleanBody = normalizeBookText(normalized.substring(bodyStart, bodyEnd));
  final effectiveBody = cleanBody.isEmpty ? normalized : cleanBody;

  return BoilerplateExtractionResult(
    cleanText: effectiveBody,
    licenseNotice: noticeParts.isEmpty ? null : noticeParts.join('\n\n---\n\n'),
  );
}
