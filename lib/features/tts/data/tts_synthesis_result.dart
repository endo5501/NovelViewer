import 'dart:typed_data';

/// What a TTS engine answers for one synthesized text.
class TtsSynthesisResult {
  const TtsSynthesisResult({required this.audio, required this.sampleRate});

  final Float32List audio;
  final int sampleRate;
}

/// A TTS engine could not load its model or synthesize.
class TtsEngineException implements Exception {
  const TtsEngineException(this.message);
  final String message;

  @override
  String toString() => 'TtsEngineException: $message';
}
