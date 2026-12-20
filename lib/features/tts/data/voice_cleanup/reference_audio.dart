import 'dart:typed_data';

/// A reference voice as the cleanup works on it: one channel of samples in
/// [-1, 1] at the file's own [sampleRate] (spec `voice-reference-cleanup`).
class MonoAudio {
  const MonoAudio({required this.samples, required this.sampleRate});

  final Float32List samples;
  final int sampleRate;

  double get seconds => samples.length / sampleRate;
}

/// Thrown when a reference cannot be read for cleanup. Names the file and the
/// reason, for the message the dialog shows.
class UnsupportedReferenceAudioException implements Exception {
  const UnsupportedReferenceAudioException(this.fileName, this.reason);

  final String fileName;
  final String reason;

  @override
  String toString() => 'UnsupportedReferenceAudioException: $fileName: $reason';
}
