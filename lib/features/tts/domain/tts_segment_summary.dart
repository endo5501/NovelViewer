/// A segment without its audio bytes.
class TtsSegmentSummary {
  final int segmentIndex;
  final String text;
  final int textOffset;
  final int textLength;
  final bool skip;
  final String? memo;
  final String? refWavPath;
  final int? sampleCount;
  final bool hasAudio;

  const TtsSegmentSummary({
    required this.segmentIndex,
    required this.text,
    required this.textOffset,
    required this.textLength,
    required this.skip,
    required this.memo,
    required this.refWavPath,
    required this.sampleCount,
    required this.hasAudio,
  });
}

/// A segment as a Drive version writes it here.
class DriveSegmentWrite {
  final int index;
  final String text;
  final int textOffset;
  final int textLength;
  final bool skip;
  final String? memo;
  final String? refWavPath;
  final int? sampleCount;

  /// Keep the audio this device already has for the segment: it is the same
  /// Drive MP3 the version names.
  final bool keepAudio;

  const DriveSegmentWrite({
    required this.index,
    required this.text,
    required this.textOffset,
    required this.textLength,
    required this.skip,
    required this.memo,
    required this.refWavPath,
    required this.sampleCount,
    required this.keepAudio,
  });
}
