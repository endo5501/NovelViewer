import 'dart:convert';

import '../../progress_sync/data/drive_app_data_client.dart';
import 'drive_names.dart';

/// A manifest written by a newer build, in a format this one cannot read.
class UnsupportedManifestFormatException implements Exception {
  final int formatVersion;

  const UnsupportedManifestFormatException(this.formatVersion);

  @override
  String toString() =>
      'UnsupportedManifestFormatException: format $formatVersion';
}

/// One segment of an episode's version on Drive.
class TtsDriveManifestSegment {
  final int index;
  final String text;
  final int textOffset;
  final int textLength;
  final bool skip;
  final String? memo;
  final String? refWav;

  /// SHA-256 of the segment's MP3, or null when the segment has no audio.
  final String? audio;

  /// Samples of the WAV the MP3 was made from.
  final int? sampleCount;

  /// Samples a decode drops from the front. Per segment, since a segment
  /// written unchanged keeps the MP3 of an earlier write (design D3).
  final int? encoderDelay;

  /// Size of the MP3.
  final int? bytes;

  /// The rate of this segment's audio, when it has audio. A segment made
  /// again with another engine keeps that engine's rate, so it can differ
  /// from the episode's [TtsDriveManifest.sampleRate].
  final int? sampleRate;

  const TtsDriveManifestSegment({
    required this.index,
    required this.text,
    required this.textOffset,
    required this.textLength,
    required this.skip,
    required this.memo,
    required this.refWav,
    required this.audio,
    required this.sampleCount,
    required this.encoderDelay,
    required this.bytes,
    this.sampleRate,
  });

  Map<String, Object?> toJson() => {
    'index': index,
    'text': text,
    'textOffset': textOffset,
    'textLength': textLength,
    'skip': skip,
    'memo': memo,
    'refWav': refWav,
    'audio': audio,
    'sampleCount': sampleCount,
    'encoderDelay': encoderDelay,
    'bytes': bytes,
    'sampleRate': sampleRate,
  };

  factory TtsDriveManifestSegment.fromJson(Map<String, Object?> json) =>
      TtsDriveManifestSegment(
        index: json['index'] as int,
        text: json['text'] as String,
        textOffset: json['textOffset'] as int,
        textLength: json['textLength'] as int,
        skip: json['skip'] as bool,
        memo: json['memo'] as String?,
        refWav: json['refWav'] as String?,
        audio: json['audio'] as String?,
        sampleCount: json['sampleCount'] as int?,
        encoderDelay: json['encoderDelay'] as int?,
        bytes: json['bytes'] as int?,
        sampleRate: json['sampleRate'] as int?,
      );

  @override
  bool operator ==(Object other) =>
      other is TtsDriveManifestSegment &&
      other.index == index &&
      other.text == text &&
      other.textOffset == textOffset &&
      other.textLength == textLength &&
      other.skip == skip &&
      other.memo == memo &&
      other.refWav == refWav &&
      other.audio == audio &&
      other.sampleCount == sampleCount &&
      other.encoderDelay == encoderDelay &&
      other.bytes == bytes &&
      other.sampleRate == sampleRate;

  @override
  int get hashCode => Object.hash(
    index,
    text,
    textOffset,
    textLength,
    skip,
    memo,
    refWav,
    audio,
    sampleCount,
    encoderDelay,
    bytes,
    sampleRate,
  );
}

/// An episode's version on Drive: the contents of its manifest file
/// (design D2).
class TtsDriveManifest {
  static const formatVersion = 1;

  final String versionId;
  final String novelId;
  final int episode;
  final String? title;
  final String textHash;

  /// `completed` or `partial`, as in `tts_episodes.status`.
  final String status;
  final int sampleRate;
  final int bitrateKbps;
  final String writtenBy;
  final DateTime writtenAt;
  final List<TtsDriveManifestSegment> segments;

  const TtsDriveManifest({
    required this.versionId,
    required this.novelId,
    required this.episode,
    required this.title,
    required this.textHash,
    required this.status,
    required this.sampleRate,
    required this.bitrateKbps,
    required this.writtenBy,
    required this.writtenAt,
    required this.segments,
  });

  int get totalBytes =>
      segments.fold(0, (sum, segment) => sum + (segment.bytes ?? 0));

  String encode() => jsonEncode({
    'formatVersion': formatVersion,
    'versionId': versionId,
    'novelId': novelId,
    'episode': episode,
    'title': title,
    'textHash': textHash,
    'status': status,
    'sampleRate': sampleRate,
    'audio': {'codec': 'mp3', 'bitrateKbps': bitrateKbps},
    'writtenBy': writtenBy,
    'writtenAt': writtenAt.toUtc().toIso8601String(),
    'segments': [for (final s in segments) s.toJson()],
  });

  /// Throws [UnsupportedManifestFormatException] for a newer format and
  /// [FormatException] for a file that is not a manifest.
  static TtsDriveManifest decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, Object?>) {
      throw const FormatException('A manifest must be a JSON object');
    }
    final version = decoded['formatVersion'];
    if (version is int && version > formatVersion) {
      throw UnsupportedManifestFormatException(version);
    }
    try {
      final audio = decoded['audio'] as Map<String, Object?>;
      return TtsDriveManifest(
        versionId: decoded['versionId'] as String,
        novelId: decoded['novelId'] as String,
        episode: decoded['episode'] as int,
        title: decoded['title'] as String?,
        textHash: decoded['textHash'] as String,
        status: decoded['status'] as String,
        sampleRate: decoded['sampleRate'] as int,
        bitrateKbps: audio['bitrateKbps'] as int,
        writtenBy: decoded['writtenBy'] as String,
        writtenAt: DateTime.parse(decoded['writtenAt'] as String),
        segments: [
          for (final s in decoded['segments'] as List<Object?>)
            TtsDriveManifestSegment.fromJson(s as Map<String, Object?>),
        ],
      );
    } on TypeError catch (e) {
      throw FormatException('Not a TTS manifest: $e');
    }
  }

  /// The properties the manifest file carries, so a listing alone can show
  /// and compare every episode. Each fits Drive's 124-byte limit on a key and
  /// its value together.
  Map<String, String> appProperties() => {
    ...TtsDriveNames.manifestProperties(novelId, episode),
    'formatVersion': '$formatVersion',
    'textHash': textHash,
    'versionId': versionId,
    'writtenBy': _fit('writtenBy', writtenBy),
    'writtenAt': writtenAt.toUtc().toIso8601String(),
    'totalBytes': '$totalBytes',
    'segments': '${segments.length}',
    if (title != null) 'title': _fit('title', title!),
  };

  static const _propertyLimit = 124;

  /// [value] cut to fit with [key] in [_propertyLimit] UTF-8 bytes, on a
  /// character boundary.
  static String _fit(String key, String value) {
    var budget = _propertyLimit - utf8.encode(key).length;
    final out = StringBuffer();
    for (final rune in value.runes) {
      final char = String.fromCharCode(rune);
      final size = utf8.encode(char).length;
      if (size > budget) break;
      budget -= size;
      out.write(char);
    }
    return out.toString();
  }

  @override
  bool operator ==(Object other) =>
      other is TtsDriveManifest &&
      other.versionId == versionId &&
      other.novelId == novelId &&
      other.episode == episode &&
      other.title == title &&
      other.textHash == textHash &&
      other.status == status &&
      other.sampleRate == sampleRate &&
      other.bitrateKbps == bitrateKbps &&
      other.writtenBy == writtenBy &&
      other.writtenAt.isAtSameMomentAs(writtenAt) &&
      _segmentsEqual(other.segments, segments);

  @override
  int get hashCode => Object.hash(versionId, novelId, episode, textHash);

  static bool _segmentsEqual(
    List<TtsDriveManifestSegment> a,
    List<TtsDriveManifestSegment> b,
  ) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// What a listing tells about an episode's version on Drive, without
/// downloading its manifest.
class TtsDriveManifestSummary {
  final String fileId;
  final String novelId;
  final int episode;
  final String textHash;
  final String versionId;
  final String writtenBy;
  final DateTime writtenAt;
  final int totalBytes;
  final int segmentCount;
  final String? title;

  /// False when a newer build wrote it: it can be deleted, not read.
  final bool isReadable;

  const TtsDriveManifestSummary({
    required this.fileId,
    required this.novelId,
    required this.episode,
    required this.textHash,
    required this.versionId,
    required this.writtenBy,
    required this.writtenAt,
    required this.totalBytes,
    required this.segmentCount,
    required this.title,
    required this.isReadable,
  });

  /// The summary of manifest [file], or null when its name or properties are
  /// not those of a manifest.
  static TtsDriveManifestSummary? fromFile(DriveFile file) {
    final key = TtsDriveNames.parseManifest(file.name);
    final props = file.appProperties;
    final version = int.tryParse(props['formatVersion'] ?? '');
    final writtenAt = DateTime.tryParse(props['writtenAt'] ?? '');
    final totalBytes = int.tryParse(props['totalBytes'] ?? '');
    final segments = int.tryParse(props['segments'] ?? '');
    final textHash = props['textHash'];
    final versionId = props['versionId'];
    if (key == null ||
        version == null ||
        writtenAt == null ||
        totalBytes == null ||
        segments == null ||
        textHash == null ||
        versionId == null) {
      return null;
    }
    return TtsDriveManifestSummary(
      fileId: file.id,
      novelId: key.novelId,
      episode: key.episode,
      textHash: textHash,
      versionId: versionId,
      writtenBy: props['writtenBy'] ?? '',
      writtenAt: writtenAt,
      totalBytes: totalBytes,
      segmentCount: segments,
      title: props['title'],
      isReadable: version <= TtsDriveManifest.formatVersion,
    );
  }
}
