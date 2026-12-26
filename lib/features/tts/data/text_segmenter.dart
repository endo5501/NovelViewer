class TextSegment {
  const TextSegment({
    required this.text,
    required this.offset,
    required this.length,
  });

  final String text;
  final int offset;
  final int length;
}

/// Index of the segment playback should start from for [startOffset], a
/// position in plain-text coordinates (the space [TextSegment.offset] uses).
///
/// Returns the last segment starting at or before [startOffset], or 0 when
/// [startOffset] is null, precedes the first segment, or [segments] is empty.
///
/// This resolves against the freshly segmented text rather than the stored
/// `tts_segments` rows: those exist only for segments that have been generated
/// or edited, so a sparse table used to collapse any later selection onto the
/// last generated segment.
int startSegmentIndexForOffset(List<TextSegment> segments, int? startOffset) {
  if (startOffset == null) return 0;
  var index = 0;
  for (var i = 0; i < segments.length; i++) {
    if (segments[i].offset > startOffset) break;
    index = i;
  }
  return index;
}

/// Offset of the segment playback should start from when the text from [start]
/// up to [end], in plain-text coordinates, is on screen.
///
/// That is the first segment starting there. One that only continues there
/// from before is passed over: starting with it would turn the view back. When
/// none starts there, it is the one [startSegmentIndexForOffset] picks for
/// [start]. Returns 0 when [segments] is empty.
int startOffsetInView(List<TextSegment> segments, int start, int end) {
  if (segments.isEmpty) return 0;
  for (final segment in segments) {
    if (segment.offset >= end) break;
    if (segment.offset >= start) return segment.offset;
  }
  return segments[startSegmentIndexForOffset(segments, start)].offset;
}

class TextSegmenter {
  const TextSegmenter();

  static final _rubyTagPattern = RegExp(
    r'<ruby>(?:<rb>)?(.*?)(?:</rb>)?(?:<rp>.*?</rp>)?<rt>(.*?)</rt>(?:<rp>.*?</rp>)?</ruby>',
  );

  static const _sentenceEnders = {'。', '！', '？'};
  // Half-width sentence enders only count as a boundary when followed by a
  // whitespace / end-of-text / closing bracket (see [_isSentenceEnderAt]).
  static const _asciiSentenceEnders = {'.', '!', '?'};
  static const _closingBrackets = {'」', '』', '）', '"', ')'};
  static const _maxSegmentLength = 200;

  List<TextSegment> splitIntoSentences(String text) {
    final spokenText = _stripRubyTags(text, useRubyText: true);
    final displayText = _stripRubyTags(text, useRubyText: false);

    final spokenSegments = _splitTextBySentence(spokenText);
    final displaySegments = _splitTextBySentence(displayText);

    List<TextSegment> merged;
    if (spokenSegments.length != displaySegments.length) {
      merged = displaySegments;
    } else {
      merged = [
        for (var i = 0; i < spokenSegments.length; i++)
          TextSegment(
            text: spokenSegments[i].text,
            offset: displaySegments[i].offset,
            length: displaySegments[i].length,
          ),
      ];
    }

    return _splitLongSegments(merged);
  }

  List<TextSegment> _splitTextBySentence(String stripped) {
    final segments = <TextSegment>[];
    var currentStart = 0;

    var i = 0;
    while (i < stripped.length) {
      if (stripped[i] == '\n') {
        _addTrimmedSegment(segments, stripped, currentStart, i);
        currentStart = i + 1;
        i++;
        continue;
      }

      if (_isSentenceEnderAt(stripped, i)) {
        var end = i + 1;
        while (end < stripped.length &&
            _closingBrackets.contains(stripped[end])) {
          end++;
        }
        _addTrimmedSegment(segments, stripped, currentStart, end);
        currentStart = end;
        i = end;
        continue;
      }

      i++;
    }

    _addTrimmedSegment(segments, stripped, currentStart, stripped.length);

    return segments;
  }

  /// Whether the character at [i] terminates a sentence.
  ///
  /// Full-width enders (`。！？`) always terminate. Half-width enders
  /// (`.!?`) only terminate when, after skipping any run of closing brackets,
  /// the next character is whitespace or the end of the text. This preserves
  /// decimals like `3.14`, keeps mid-word periods intact, and avoids absorbing
  /// an opening quote (e.g. `A."Bcd`) into the previous sentence while still
  /// splitting real dialogue like `"OK." She` after the closing quote.
  bool _isSentenceEnderAt(String text, int i) {
    final char = text[i];
    if (_sentenceEnders.contains(char)) return true;
    if (!_asciiSentenceEnders.contains(char)) return false;
    var j = i + 1;
    while (j < text.length && _closingBrackets.contains(text[j])) {
      j++;
    }
    return j >= text.length || _isWhitespace(text[j]);
  }

  bool _isWhitespace(String char) => char.trim().isEmpty;

  List<TextSegment> _splitLongSegments(List<TextSegment> segments) {
    final result = <TextSegment>[];
    for (final segment in segments) {
      if (segment.text.length <= _maxSegmentLength) {
        result.add(segment);
      } else {
        result.addAll(_splitByLength(segment));
      }
    }
    return result;
  }

  List<TextSegment> _splitByLength(TextSegment segment) {
    final result = <TextSegment>[];
    var text = segment.text;
    final totalTextLen = text.length;
    final totalDisplayLen = segment.length;
    var displayOffset = segment.offset;
    var displayRemaining = totalDisplayLen;

    while (text.length > _maxSegmentLength) {
      final splitPos = _findSplitPosition(text);
      // Whitespace dropped from the remainder by trimLeft() still occupies
      // display positions, so the display cursor must advance past it to keep
      // subsequent offsets aligned with the source text.
      final remainder = text.substring(splitPos);
      final trimmedRemainder = remainder.trimLeft();
      final droppedLen = remainder.length - trimmedRemainder.length;

      final splitDisplayLen = totalTextLen == totalDisplayLen
          ? splitPos
          : (splitPos / totalTextLen * totalDisplayLen).round().clamp(
              0,
              displayRemaining,
            );
      result.add(
        TextSegment(
          text: text.substring(0, splitPos),
          offset: displayOffset,
          length: splitDisplayLen,
        ),
      );
      // For plain text the dropped whitespace maps 1:1 to display positions;
      // for ruby-substituted text the proportional estimate already covers it.
      final displayAdvance = totalTextLen == totalDisplayLen
          ? splitDisplayLen + droppedLen
          : splitDisplayLen;
      displayOffset += displayAdvance;
      displayRemaining -= displayAdvance;
      text = trimmedRemainder;
    }

    if (text.isNotEmpty) {
      result.add(
        TextSegment(
          text: text,
          offset: displayOffset,
          length: displayRemaining,
        ),
      );
    }

    return result;
  }

  int _findSplitPosition(String text) {
    // Within the first _maxSegmentLength characters, find the last comma
    // (full-width 「、」 or half-width ",") and the last whitespace.
    var lastComma = -1;
    var lastSpace = -1;
    for (var i = 0; i < _maxSegmentLength && i < text.length; i++) {
      final char = text[i];
      if (char == '、' || char == ',') {
        lastComma = i;
      } else if (_isWhitespace(char)) {
        lastSpace = i;
      }
    }
    if (lastComma > 0) {
      return lastComma + 1; // Include the comma in the first segment
    }
    if (lastSpace > 0) {
      // Split before the whitespace (word boundary); the remaining text is
      // left-trimmed by the caller, dropping the leading whitespace.
      return lastSpace;
    }
    // No comma or whitespace found — force split at _maxSegmentLength
    return _maxSegmentLength;
  }

  void _addTrimmedSegment(
    List<TextSegment> segments,
    String text,
    int start,
    int end,
  ) {
    if (start >= end) return;
    final raw = text.substring(start, end);
    final trimmedLeft = raw.trimLeft();
    final leadingSpaces = raw.length - trimmedLeft.length;
    final chunk = trimmedLeft.trimRight();
    if (chunk.isNotEmpty) {
      segments.add(
        TextSegment(
          text: chunk,
          offset: start + leadingSpaces,
          length: chunk.length,
        ),
      );
    }
  }

  String _stripRubyTags(String text, {bool useRubyText = false}) {
    return text.replaceAllMapped(_rubyTagPattern, (match) {
      if (useRubyText) {
        final ruby = match.group(2) ?? '';
        return ruby.trim().isEmpty ? (match.group(1) ?? '') : ruby;
      }
      return match.group(1) ?? '';
    });
  }
}
