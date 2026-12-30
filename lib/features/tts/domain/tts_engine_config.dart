import 'package:flutter_riverpod/flutter_riverpod.dart';
// `ProviderListenable` is the upper bound that both `WidgetRef.read` and
// `ProviderContainer.read` accept. It lives in the auxiliary `misc.dart`
// entry point rather than the main flutter_riverpod export, so import it
// from there to keep [ProviderReader] matching those signatures.
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:path/path.dart' as p;

import '../data/tts_engine_type.dart';
import '../data/voice_reference_service.dart';
import 'tts_ref_wav_resolver.dart';
import '../providers/tts_settings_providers.dart';

/// Reads a provider's current value without subscribing.
///
/// Compatible with `WidgetRef.read`, `Ref.read`, and `ProviderContainer.read`.
typedef ProviderReader = T Function<T>(ProviderListenable<T> provider);

const int _piperSampleRate = 22050;
const int _irodoriSampleRate = 48000;

/// Engine-specific configuration for TTS synthesis.
///
/// Sealed so the type system enforces an exhaustive switch over the supported
/// engines. Each subclass carries only the fields that the corresponding
/// native engine consumes — adding a Piper-only knob to Irodori-TTS (or vice
/// versa) is a compile-time error.
sealed class TtsEngineConfig {
  const TtsEngineConfig({required this.modelDir, required this.sampleRate});

  /// Filesystem location of the engine's model. For Irodori-TTS this is the
  /// directory holding the GGUF; for Piper this is the absolute path to the
  /// `.onnx` model file.
  final String modelDir;

  /// PCM sample rate produced by the engine (Hz).
  final int sampleRate;

  /// Cache key for the underlying isolate's `loadModel`. Two configs that
  /// share the same key produce the same loaded model — useful so Irodori-TTS
  /// regenerate calls that swap only `refWavPath` (synthesis-time, not
  /// load-time) don't trigger a needless model reload.
  Object get modelLoadKey;

  /// Build the engine config for [type] by reading the relevant Riverpod
  /// providers via [read].
  ///
  /// All reads use `read` (not `watch`), so callers do not subscribe to
  /// rebuilds.
  static TtsEngineConfig resolveFromReader(
    ProviderReader read,
    TtsEngineType type,
  ) {
    return switch (type) {
      TtsEngineType.piper => _resolvePiper(read),
      TtsEngineType.irodori => _resolveIrodori(read),
    };
  }

  /// Convenience wrapper around [resolveFromReader] for widget code.
  static TtsEngineConfig resolveFromRef(WidgetRef ref, TtsEngineType type) {
    return resolveFromReader(<T>(p) => ref.read(p), type);
  }

  /// Maps a segment [memo] to the synthesis-time `caption` for [config].
  ///
  /// Only Irodori consumes the memo as a caption (design D8); for Piper
  /// this always returns `null` so the memo never influences synthesis. A
  /// `null` or empty memo yields `null` (clone-only / plain synthesis).
  /// The rule lives here rather than in the UI because synthesis is reached
  /// from streaming generation, the edit dialog's regenerate and the
  /// re-synthesis of a stored segment.
  static String? captionFromMemo(TtsEngineConfig config, String? memo) {
    if (config is! IrodoriEngineConfig) return null;
    if (memo == null || memo.isEmpty) return null;
    return memo;
  }

  /// Fallback reference WAV path for synthesis-time voice cloning, used when
  /// a segment/episode specifies no override of its own.
  ///
  /// Piper has no voice cloning, so this is always `null` for it. Centralised
  /// here so every call site that resolves a fallback ref WAV (edit
  /// controller, streaming controller) uses the same rule instead of
  /// repeating the switch.
  String? get synthesisFallbackRefWavPath => switch (this) {
    IrodoriEngineConfig(:final refWavPath) => refWavPath,
    PiperEngineConfig() => null,
  };

  /// The reference-voice extensions this engine reads, in lower case.
  ///
  /// A stored reference outside them is treated as none (see
  /// [TtsRefWavResolver.resolve] and the global fallback below), matching the
  /// voice selector, which lists only these. Piper takes no reference, so its
  /// set is empty.
  Set<String> get acceptedReferenceExtensions =>
      referenceExtensionsFor(switch (this) {
        IrodoriEngineConfig() => TtsEngineType.irodori,
        PiperEngineConfig() => TtsEngineType.piper,
      });

  /// The reference-voice extensions [type] reads: the one rule both synthesis
  /// and the voice selector follow. speech.cpp reads WAVE only, so an MP3 is
  /// written as a WAVE before it is given (`mp3-reference-decoding`).
  static Set<String> referenceExtensionsFor(TtsEngineType type) =>
      switch (type) {
        TtsEngineType.irodori => VoiceReferenceService.supportedExtensions,
        TtsEngineType.piper => const <String>{},
      };

  /// Whether the text made from the novel loses its tag brackets before it is
  /// spoken: true for Irodori-TTS, whose model reads `[...]` and `<...>` in the
  /// text as tags, so the novel's brackets are not followed as directions. Text
  /// edited on the edit screen keeps them (irodori-v5-speech-cpp design D6).
  bool get stripsTextTags => switch (this) {
    IrodoriEngineConfig() => true,
    PiperEngineConfig() => false,
  };
}

class PiperEngineConfig extends TtsEngineConfig {
  const PiperEngineConfig({
    required super.modelDir,
    required super.sampleRate,
    required this.dicDir,
    required this.lengthScale,
    required this.noiseScale,
    required this.noiseW,
  });

  /// Absolute path to the OpenJTalk dictionary directory used by Piper.
  final String dicDir;

  /// Phoneme duration scaling — higher values yield slower speech.
  final double lengthScale;

  /// Synthesis noise scale.
  final double noiseScale;

  /// Synthesis noise-W scale (controls noise duration).
  final double noiseW;

  @override
  Object get modelLoadKey =>
      (TtsEngineType.piper, modelDir, dicDir, lengthScale, noiseScale, noiseW);
}

class IrodoriEngineConfig extends TtsEngineConfig {
  const IrodoriEngineConfig({
    required super.modelDir,
    required super.sampleRate,
    this.refWavPath,
  });

  /// Absolute path to a reference recording used for voice cloning.
  /// `null` disables cloning.
  final String? refWavPath;

  // refWavPath is a synthesis-time parameter, passed per call like the
  // caption, so changing it must not reload the model.
  @override
  Object get modelLoadKey => (TtsEngineType.irodori, modelDir);
}

PiperEngineConfig _resolvePiper(ProviderReader read) {
  final piperDir = read(piperModelDirProvider);
  final modelName = read(piperModelNameProvider);
  return PiperEngineConfig(
    modelDir: p.join(piperDir, '$modelName.onnx'),
    sampleRate: _piperSampleRate,
    dicDir: read(piperDicDirProvider),
    lengthScale: read(piperLengthScaleProvider),
    noiseScale: read(piperNoiseScaleProvider),
    noiseW: read(piperNoiseWProvider),
  );
}

IrodoriEngineConfig _resolveIrodori(ProviderReader read) {
  final modelDir = read(irodoriModelDirProvider);
  // A stored choice the engine cannot read is spoken without a reference, as
  // the selector shows it as none; the stored value is kept.
  final refWavFileName = read(ttsRefWavPathProvider);
  final voiceService = read(voiceReferenceServiceProvider);
  final refWavPath = refWavFileName.isNotEmpty && voiceService != null
      ? TtsRefWavResolver.resolve(
          storedPath: refWavFileName,
          fallbackPath: null,
          resolver: voiceService.resolveVoiceFilePath,
          acceptedExtensions: TtsEngineConfig.referenceExtensionsFor(
            TtsEngineType.irodori,
          ),
        )
      : null;
  return IrodoriEngineConfig(
    modelDir: modelDir,
    sampleRate: _irodoriSampleRate,
    refWavPath: refWavPath,
  );
}
