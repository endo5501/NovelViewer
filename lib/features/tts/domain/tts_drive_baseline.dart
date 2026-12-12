import 'dart:convert';

/// One segment of the version this device last wrote to or read from Drive:
/// what the device compares its segments with to tell whether it changed
/// them since (design D3 of tts-audio-drive-transfer).
class TtsDriveBaselineSegment {
  final int index;
  final String text;
  final bool skip;
  final String? memo;
  final String? refWav;

  /// The SHA-256 of the segment's MP3 on Drive, or null when it had none.
  final String? audio;

  const TtsDriveBaselineSegment({
    required this.index,
    required this.text,
    required this.skip,
    required this.memo,
    required this.refWav,
    required this.audio,
  });

  Map<String, Object?> toJson() => {
    'index': index,
    'text': text,
    'skip': skip,
    'memo': memo,
    'refWav': refWav,
    'audio': audio,
  };

  factory TtsDriveBaselineSegment.fromJson(Map<String, Object?> json) =>
      TtsDriveBaselineSegment(
        index: json['index'] as int,
        text: json['text'] as String,
        skip: json['skip'] as bool,
        memo: json['memo'] as String?,
        refWav: json['refWav'] as String?,
        audio: json['audio'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      other is TtsDriveBaselineSegment &&
      other.index == index &&
      other.text == text &&
      other.skip == skip &&
      other.memo == memo &&
      other.refWav == refWav &&
      other.audio == audio;

  @override
  int get hashCode => Object.hash(index, text, skip, memo, refWav, audio);
}

/// The version of an episode this device last exchanged with Drive.
class TtsDriveBaseline {
  /// The Drive version's id: a new one per write, so a different id on Drive
  /// means another device wrote since.
  final String versionId;
  final String textHash;
  final List<TtsDriveBaselineSegment> segments;
  final DateTime exchangedAt;

  const TtsDriveBaseline({
    required this.versionId,
    required this.textHash,
    required this.segments,
    required this.exchangedAt,
  });

  static String encodeSegments(List<TtsDriveBaselineSegment> segments) =>
      jsonEncode([for (final s in segments) s.toJson()]);

  static List<TtsDriveBaselineSegment> decodeSegments(String json) => [
    for (final s in jsonDecode(json) as List<Object?>)
      TtsDriveBaselineSegment.fromJson(s as Map<String, Object?>),
  ];

  @override
  bool operator ==(Object other) =>
      other is TtsDriveBaseline &&
      other.versionId == versionId &&
      other.textHash == textHash &&
      other.exchangedAt.isAtSameMomentAs(exchangedAt) &&
      _listEquals(other.segments, segments);

  @override
  int get hashCode => Object.hash(
    versionId,
    textHash,
    exchangedAt.microsecondsSinceEpoch,
    Object.hashAll(segments),
  );

  static bool _listEquals(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
