import 'dart:typed_data';

/// A reference voice as the cleanup works on it: one channel of samples in
/// [-1, 1] at the file's own [sampleRate] (spec `voice-reference-cleanup`).
class MonoAudio {
  const MonoAudio({required this.samples, required this.sampleRate});

  final Float32List samples;
  final int sampleRate;

  double get seconds => samples.length / sampleRate;
}

/// Why a reference could not be read, for the message the dialog shows.
enum ReferenceAudioProblem {
  /// A format the cleanup does not read, or a file that does not decode.
  unsupportedFormat,

  /// An MP3 in a build without the MP3 decoder library.
  mp3DecoderUnavailable,

  /// The file could not be opened or read.
  unreadable,
}

/// Thrown when a reference cannot be read for cleanup. Names the file, the
/// kind of [problem], and the [reason] in detail.
class UnsupportedReferenceAudioException implements Exception {
  const UnsupportedReferenceAudioException(
    this.fileName,
    this.reason, {
    this.problem = ReferenceAudioProblem.unsupportedFormat,
  });

  final String fileName;
  final String reason;
  final ReferenceAudioProblem problem;

  @override
  String toString() => 'UnsupportedReferenceAudioException: $fileName: $reason';
}
