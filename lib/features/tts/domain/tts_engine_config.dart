import 'package:flutter_riverpod/flutter_riverpod.dart';
// `ProviderListenable` is the upper bound that both `WidgetRef.read` and
// `ProviderContainer.read` accept. It lives in the auxiliary `misc.dart`
// entry point rather than the main flutter_riverpod export, so import it
// from there to keep [ProviderReader] matching those signatures.
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:path/path.dart' as p;

import '../data/irodori_model_variant.dart';
import '../data/tts_engine_type.dart';
import '../data/voice_reference_service.dart';
import 'tts_ref_wav_resolver.dart';
import '../providers/tts_settings_providers.dart';

/// Reads a provider's current value without subscribing.
///
/// Compatible with `WidgetRef.read`, `Ref.read`, and `ProviderContainer.read`.
typedef ProviderReader = T Function<T>(ProviderListenable<T> provider);

const int _qwen3SampleRate = 24000;
const int _piperSampleRate = 22050;
const int _irodoriSampleRate = 48000;

/// Engine-specific configuration for TTS synthesis.
///
/// Sealed so the type system enforces an exhaustive switch over the supported
/// engines. Each subclass carries only the fields that the corresponding
/// native engine consumes — adding a Piper-only knob to Qwen3 (or vice versa)
/// is a compile-time error.
sealed class TtsEngineConfig {
  const TtsEngineConfig({required this.modelDir, required this.sampleRate});

  /// Filesystem location of the engine's model. For Qwen3 this is a directory
  /// containing the model files; for Piper this is the absolute path to the
  /// `.onnx` model file.
  final String modelDir;

  /// PCM sample rate produced by the engine (Hz).
  final int sampleRate;

  /// Cache key for the underlying isolate's `loadModel`. Two configs that
  /// share the same key produce the same loaded model — useful so Qwen3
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
      TtsEngineType.qwen3 => _resolveQwen3(read),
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
  /// Only Irodori consumes the memo as a caption (design D8); for Qwen3/Piper
  /// this always returns `null` so the memo never influences synthesis. A
  /// `null` or empty memo yields `null` (clone-only / plain synthesis).
  /// Centralised here so every synthesis call site applies the same rule.
  ///
  /// The variant may also refuse captions, via
  /// [IrodoriModelVariant.supportsCaption]. No shipped variant does today: v4
  /// used to, because a reference voice and a caption together made it append
  /// a short phrase that is not in the text, and the engine's duration
  /// correction removes that.
  ///
  /// The gate stays for the next variant that needs it, and lives here rather
  /// than in the settings UI because synthesis is reached from three call
  /// sites — streaming generation, the edit dialog's regenerate, and
  /// re-synthesis of a stored segment — and a UI-only gate would leak through
  /// the paths that never touch the UI.
  static String? captionFromMemo(TtsEngineConfig config, String? memo) {
    if (config is! IrodoriEngineConfig) return null;
    if (!config.supportsCaption) return null;
    if (memo == null || memo.isEmpty) return null;
    return memo;
  }

  /// Fallback reference WAV path for synthesis-time voice cloning, used when
  /// a segment/episode specifies no override of its own.
  ///
  /// Qwen3 and Irodori share the voice reference library (design D9) and
  /// both expose a synthesis-time `refWavPath`, so this returns it for
  /// either. Piper has no voice cloning, so this is always `null` for
  /// [PiperEngineConfig]. Centralised here so every call site that resolves
  /// a fallback ref WAV (edit controller, streaming controller) uses the
  /// same rule instead of repeating the switch.
  String? get synthesisFallbackRefWavPath => switch (this) {
    Qwen3EngineConfig(:final refWavPath) => refWavPath,
    IrodoriEngineConfig(:final refWavPath) => refWavPath,
    PiperEngineConfig() => null,
  };

  /// The reference-voice extensions this engine reads, in lower case.
  ///
  /// A stored reference outside them is treated as none (see
  /// [TtsRefWavResolver.resolve] and the global fallback below), matching the
  /// voice selector, which lists only these. Piper takes no reference, so its
  /// set is empty.
  Set<String> get acceptedReferenceExtensions => switch (this) {
    Qwen3EngineConfig() => referenceExtensionsFor(TtsEngineType.qwen3),
    IrodoriEngineConfig(:final variant) => referenceExtensionsFor(
      TtsEngineType.irodori,
      irodoriVariant: variant,
    ),
    PiperEngineConfig() => referenceExtensionsFor(TtsEngineType.piper),
  };

  /// The reference-voice extensions [type] reads, with the Irodori
  /// [irodoriVariant] in use: the one rule both synthesis and the voice
  /// selector follow.
  static Set<String> referenceExtensionsFor(
    TtsEngineType type, {
    IrodoriModelVariant? irodoriVariant,
  }) => switch (type) {
    TtsEngineType.qwen3 => VoiceReferenceService.supportedExtensions,
    TtsEngineType.irodori =>
      irodoriVariant?.referenceExtensions ??
          VoiceReferenceService.supportedExtensions,
    TtsEngineType.piper => const <String>{},
  };

  /// Whether the text made from the novel loses its tag brackets before it
  /// is spoken: true for the Irodori variant that reads tags in the text
  /// (v5), so the novel's brackets are not followed as directions. Text
  /// edited on the edit screen keeps them (irodori-v5-speech-cpp design D6).
  bool get stripsTextTags => switch (this) {
    IrodoriEngineConfig(:final variant) => variant.readsTextTags,
    Qwen3EngineConfig() || PiperEngineConfig() => false,
  };

  /// Irodori-only synthesis-time parameters (speaker/caption guidance scales
  /// and diffusion step count), bundled as a single record so call sites can
  /// extract all three with one type check instead of three separate
  /// `config is IrodoriEngineConfig ? config.x : null` expressions.
  ///
  /// `null` for qwen3/piper, which do not have these parameters.
  ({
    double speakerGuidanceScale,
    double captionGuidanceScale,
    int numInferenceSteps,
  })?
  get irodoriSynthesisParams => switch (this) {
    IrodoriEngineConfig(
      :final speakerGuidanceScale,
      :final captionGuidanceScale,
      :final numInferenceSteps,
    ) =>
      (
        speakerGuidanceScale: speakerGuidanceScale,
        captionGuidanceScale: captionGuidanceScale,
        numInferenceSteps: numInferenceSteps,
      ),
    Qwen3EngineConfig() => null,
    PiperEngineConfig() => null,
  };
}

class Qwen3EngineConfig extends TtsEngineConfig {
  const Qwen3EngineConfig({
    required super.modelDir,
    required super.sampleRate,
    required this.languageId,
    this.refWavPath,
    this.embeddingCacheDir,
  });

  /// IETF / Qwen3 language code (e.g. 2058 for ja).
  final int languageId;

  /// Absolute path to a reference WAV used for voice cloning. `null` disables
  /// voice cloning and uses the model's default voice.
  final String? refWavPath;

  /// Directory under which speaker-embedding caches are stored. `null`
  /// disables embedding caching.
  final String? embeddingCacheDir;

  // refWavPath is synthesis-time (passed per-call), so it is intentionally
  // omitted from the load key — swapping it must not reload the model.
  @override
  Object get modelLoadKey =>
      (TtsEngineType.qwen3, modelDir, languageId, embeddingCacheDir);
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
    required this.variant,
    this.refWavPath,
    required this.speakerGuidanceScale,
    required this.captionGuidanceScale,
    required this.numInferenceSteps,
  });

  /// Which Irodori model generation is selected (v3 / v4).
  ///
  /// Unlike the synthesis-time knobs below, this selects a different GGUF on
  /// disk, so it participates in [modelLoadKey].
  final IrodoriModelVariant variant;

  /// Whether the selected [variant] accepts a caption. v4 does not — see
  /// [TtsEngineConfig.captionFromMemo].
  bool get supportsCaption => variant.supportsCaption;

  /// Absolute path to a reference WAV used for voice cloning (synthesis-time,
  /// shares the same voice library as Qwen3). `null` disables cloning.
  final String? refWavPath;

  /// Balances adherence to the reference voice vs. the caption (design D8).
  final double speakerGuidanceScale;

  /// Balances adherence to the caption vs. the reference voice.
  final double captionGuidanceScale;

  /// Number of RF diffusion sampling steps.
  final int numInferenceSteps;

  // refWavPath / guidance scales / steps are synthesis-time parameters
  // (passed per-call, like caption), so they are intentionally omitted from
  // the load key — changing them must not reload the model (design D8).
  // `variant` is different: it points at a different GGUF, so it must.
  @override
  Object get modelLoadKey => (TtsEngineType.irodori, modelDir, variant);
}

Qwen3EngineConfig _resolveQwen3(ProviderReader read) {
  final modelDir = read(ttsModelDirProvider);
  final language = read(ttsLanguageProvider);
  final refWavFileName = read(ttsRefWavPathProvider);
  final voiceService = read(voiceReferenceServiceProvider);
  final refWavPath = refWavFileName.isNotEmpty && voiceService != null
      ? voiceService.resolveVoiceFilePath(refWavFileName)
      : null;
  return Qwen3EngineConfig(
    modelDir: modelDir,
    sampleRate: _qwen3SampleRate,
    languageId: language.languageId,
    refWavPath: refWavPath,
    embeddingCacheDir: read(embeddingCacheDirProvider),
  );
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
  final variant = read(irodoriModelVariantProvider);
  // Shared voice reference library — same provider/service as Qwen3 (D9). A
  // stored choice the variant cannot read (an MP3 on speech.cpp) is spoken
  // without a reference, as the selector shows it as none; the stored value
  // is kept for a platform that reads it.
  final refWavFileName = read(ttsRefWavPathProvider);
  final voiceService = read(voiceReferenceServiceProvider);
  final refWavPath = refWavFileName.isNotEmpty && voiceService != null
      ? TtsRefWavResolver.resolve(
          storedPath: refWavFileName,
          fallbackPath: null,
          resolver: voiceService.resolveVoiceFilePath,
          acceptedExtensions: variant.referenceExtensions,
        )
      : null;
  return IrodoriEngineConfig(
    modelDir: modelDir,
    sampleRate: _irodoriSampleRate,
    variant: variant,
    refWavPath: refWavPath,
    speakerGuidanceScale: read(irodoriSpeakerGuidanceScaleProvider),
    captionGuidanceScale: read(irodoriCaptionGuidanceScaleProvider),
    numInferenceSteps: read(irodoriNumInferenceStepsProvider),
  );
}
