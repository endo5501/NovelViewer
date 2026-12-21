import 'package:novel_viewer/shared/platform/platform_capabilities.dart';

import 'voice_reference_service.dart';

/// The native runtime a variant's GGUF is read by.
///
/// The worker opens the engine the variant names, never one chosen by the
/// platform: the desktop has both.
enum IrodoriRuntime {
  /// audio.cpp, desktop only. Its models exceed the memory an iPad grants an
  /// app.
  audioCpp,

  /// speech.cpp: v4.1 Small MF on iOS (speech-cpp-ios-build), v5 Small and
  /// its PDD 4step distillation on the desktop and iOS
  /// (speech-cpp-desktop-build).
  speechCpp,
}

/// Selectable Irodori-TTS model generation.
///
/// v4 was once offered as a caption-less alternative: measured on the v4 Small
/// release (audio.cpp `238ab6a`), it appended a short phrase that is not in the
/// input text whenever a reference voice **and** a caption were supplied
/// together — 10 out of 10 runs. The cause was the duration predictor asking
/// for more time than the text needs, and the engine's duration correction
/// bounds the length instead, so both variants take captions now.
///
/// v4.1 Small MF runs on speech.cpp, the runtime Irodori-TTS has on iOS: on an
/// iPad mini (A17 Pro, 8GB) its F16 model left at least 1,349 MiB of the app's
/// memory free, where audio.cpp's v3 f16 did not fit (speech-cpp-ios-spike,
/// 2026-10-24).
///
/// v5 Small also runs on speech.cpp, on the desktop beside audio.cpp's v3 and
/// v4 and on iOS beside v4.1 Small MF. v5 Small PDD 4step, DeNA's
/// distillation of v5 into 4 steps, runs wherever v5 does and comes after it.
/// The v5s are last so neither lineup's default changes.
///
/// See spec `irodori-model-variant` and `irodori-duration-correction`.
enum IrodoriModelVariant {
  v3(
    storageKey: 'v3',
    label: 'v3 600M VoiceDesign',
    modelDirName: 'Irodori-TTS-600M-v3-VoiceDesign-GGUF',
    ggufFileName: 'irodori-tts-600m-v3-voicedesign-f16.gguf',
    expectedFileSize: 1463787680,
    supportsCaption: true,
    needsDurationCorrection: false,
    runtime: IrodoriRuntime.audioCpp,
    lineups: {IrodoriLineup.desktop},
    acceptsGuidance: true,
  ),
  v4(
    storageKey: 'v4',
    label: 'v4 Small',
    modelDirName: 'Irodori-TTS-v4-Small-GGUF',
    ggufFileName: 'irodori-tts-v4-small-f16.gguf',
    expectedFileSize: 1762161536,
    supportsCaption: true,
    needsDurationCorrection: true,
    runtime: IrodoriRuntime.audioCpp,
    lineups: {IrodoriLineup.desktop},
    acceptsGuidance: true,
  ),
  v41Mf(
    storageKey: 'v4.1-mf',
    label: 'v4.1 Small MF',
    modelDirName: 'Irodori-TTS-v4.1-Small-MF-GGUF',
    // F16 rather than a smaller type: in the listening check on the iPad, Q8_0
    // slurred some words and Q4_K broke up (speech-cpp-ios-spike).
    ggufFileName: 'Irodori-TTS-866M-MF-v4.1-F16.gguf',
    expectedFileSize: 1920321792,
    supportsCaption: true,
    needsDurationCorrection: false,
    runtime: IrodoriRuntime.speechCpp,
    lineups: {IrodoriLineup.ios},
    acceptsGuidance: false,
    sourceUrl:
        'https://huggingface.co/sakasegawa/Irodori-TTS-v4.1-Small-MF-GGUF/'
        'resolve/9db7da1bec3d1069ef8e29732e0497be60c7b047',
    sha256: 'e237dc3eefe469b8bba87872beacf12fb7fe00dbdf85767edca8ec04ab910d13',
  ),
  v5(
    storageKey: 'v5',
    label: 'v5 Small',
    modelDirName: 'Irodori-TTS-v5-Small-GGUF',
    // Q8_0: speech.cpp's own choice for v5, measured on Metal and on Vulkan
    // (RTX 2080). The Vulkan q8_0 saturation seen with audio.cpp's ggml is
    // checked by ear on the reader's Windows GPU (design D9).
    ggufFileName: 'Irodori-TTS-1.3B-v5-Q8_0.gguf',
    expectedFileSize: 1658369632,
    supportsCaption: true,
    needsDurationCorrection: false,
    runtime: IrodoriRuntime.speechCpp,
    lineups: {IrodoriLineup.desktop, IrodoriLineup.ios},
    acceptsGuidance: true,
    readsTextTags: true,
    slowOnIos: true,
    sourceUrl:
        'https://huggingface.co/sakasegawa/Irodori-TTS-v5-Small-GGUF/'
        'resolve/2ee8d8a2446038ea34ef09d55f5c0ad51251af33',
    sha256: 'b7e32a22df96c0de6c720b8f1fefcb44e4f4f2660e8e55d1ca310e703ac6cda7',
  ),
  v5Pdd4(
    storageKey: 'v5-pdd4',
    label: 'v5 Small PDD 4step',
    modelDirName: 'Irodori-TTS-v5-Small-PDD-4step-GGUF',
    // Q8_0, speech.cpp's own choice for the PDD models, pinned as speech.cpp
    // v0.20.0's catalog pins it.
    ggufFileName: 'Irodori-TTS-1.3B-PDD-4step-v5-Q8_0.gguf',
    expectedFileSize: 1759757216,
    supportsCaption: true,
    needsDurationCorrection: false,
    runtime: IrodoriRuntime.speechCpp,
    lineups: {IrodoriLineup.desktop, IrodoriLineup.ios},
    // The steps and the guidance are distilled into the model, and
    // speech.cpp refuses those options for it.
    acceptsGuidance: false,
    readsTextTags: true,
    codecDecoder: 'w768-48k',
    sourceUrl:
        'https://huggingface.co/sakasegawa/'
        'Irodori-TTS-v5-Small-PDD-4step-GGUF/'
        'resolve/555e378bc9b97d75ea17888bfc2c03dcd256d479',
    sha256: '33b87bec3b9bcc7d777b7ecdaebd2b987584883098e119949f9aaf40cb3ad25d',
  );

  const IrodoriModelVariant({
    required this.storageKey,
    required this.label,
    required this.modelDirName,
    required this.ggufFileName,
    required this.expectedFileSize,
    required this.supportsCaption,
    required this.needsDurationCorrection,
    required this.runtime,
    required this.lineups,
    required this.acceptsGuidance,
    this.readsTextTags = false,
    this.slowOnIos = false,
    this.codecDecoder,
    this.sourceUrl,
    this.sha256,
  });

  /// Where the audio.cpp GGUFs are mirrored, each under its [modelDirName].
  static const _audioCppMirrorUrl =
      'https://huggingface.co/endo5501/audio.cpp/resolve/main';

  /// Value persisted in SharedPreferences. Stable across releases.
  final String storageKey;

  /// Human-readable name for the settings UI.
  final String label;

  /// Directory (under the models root) holding this variant's single GGUF.
  ///
  /// The native loader refuses to start when a model directory contains more
  /// than one `.gguf`, so each variant gets its own directory and the
  /// download service must not leave a stray file behind.
  final String modelDirName;

  /// The single GGUF file for this variant.
  ///
  /// f16, never q8_0: ggml's Vulkan backend saturates its output to a constant
  /// full scale with q8_0 weights, and Vulkan is the production Windows
  /// backend (design D7).
  final String ggufFileName;

  /// Exact byte size pinned for [ggufFileName].
  ///
  /// Trusting a hardcoded, independently-known-good size lets a
  /// corrupt-but-complete transfer be rejected instead of self-certifying as
  /// valid (memory: project-piper-model-runner-mismatch).
  final int expectedFileSize;

  /// Whether a caption may be sent to this variant's engine.
  ///
  /// Both variants accept one today. The flag stays so a future variant that
  /// cannot take a caption is excluded by changing this table rather than the
  /// synthesis call sites.
  final bool supportsCaption;

  /// Whether captioned synthesis needs the engine's duration correction.
  ///
  /// The correction bounds the generated length to roughly what the text
  /// needs, using a character rule calibrated on v4 (0.207 s per spoken
  /// codepoint, fitted on three measurements). v4 needs it: without it a
  /// reference voice and a caption together make it append a phrase that is
  /// not in the text.
  ///
  /// v3 does not. It never showed the artifact, and its captioned output ends
  /// only ~0.12 s inside what the character rule would allow, so applying a
  /// bound calibrated elsewhere could cut speech that is correct today.
  final bool needsDurationCorrection;

  /// The native runtime this variant's GGUF is read by.
  final IrodoriRuntime runtime;

  /// The platform lineups that offer this variant (`platform-capabilities`).
  /// The desktop does not offer v4.1 Small MF, by the reader's choice.
  final Set<IrodoriLineup> lineups;

  /// Whether the model reads `[...]` and `<...>` in the text as tags. Only the
  /// v5s do; the text made from the novel loses those brackets before the
  /// dictionary, so the novel's own brackets are not taken as directions
  /// (`TtsEngineConfig.stripsTextTags`).
  final bool readsTextTags;

  /// Whether generating on iOS takes too long. v5 does: its 125-character
  /// sentence measured an RTF of 2.48 on an iPad mini (A17 Pro, 2026-12-11),
  /// and playback generates each sentence before playing it, so every
  /// sentence waits that long. The settings tell the reader so, and that
  /// fewer steps help (irodori-v5-speech-cpp design D8).
  final bool slowOnIos;

  /// The decoder speech.cpp turns this variant's latent into audio with, sent
  /// as `codec_decoder` with every request; null for the codec's own.
  ///
  /// v5 PDD 4step's file holds DeNA's distilled decoders beside the codec's.
  /// It takes `w768-48k`, which sounds as the codec's own decoder does
  /// (UTMOS 2.610 against 2.607, the same CER) and is about 1.8 times as
  /// fast on an M5 (irodori-v5-pdd4 design D3).
  final String? codecDecoder;

  /// Whether synthesis on this variant takes the speaker and caption guidance
  /// scales and the step count.
  ///
  /// v4.1 Small MF and v5 Small PDD 4step do not: MeanFlow and PDD folded
  /// the guidance into their training, and speech.cpp refuses those options
  /// for them.
  final bool acceptsGuidance;

  /// The pinned folder [ggufFileName] is fetched from, or null for the
  /// audio.cpp mirror, where the file sits under its [modelDirName].
  final String? sourceUrl;

  /// SHA-256 of [ggufFileName], checked once a download completes. Null where
  /// only the size is pinned.
  final String? sha256;

  /// The reference-voice extensions this variant accepts, in lower case. The
  /// same on every runtime: speech.cpp reads WAVE only, so an MP3 is written
  /// as a WAVE before it is given (`mp3-reference-decoding`).
  Set<String> get referenceExtensions =>
      VoiceReferenceService.supportedExtensions;

  /// The URL the GGUF is downloaded from.
  String get downloadUrl => sourceUrl == null
      ? '$_audioCppMirrorUrl/$relativeGgufPath'
      : '$sourceUrl/$ggufFileName';

  /// POSIX-style path of the GGUF relative to the models root.
  String get relativeGgufPath => '$modelDirName/$ggufFileName';

  /// Resolves a persisted [storageKey] back to a variant.
  ///
  /// Falls back to [IrodoriModelVariant.v3] for null, empty, or unrecognised
  /// values, so an unreadable preference lands on the longer-established
  /// variant rather than switching the user's voice generation under them.
  static IrodoriModelVariant fromStorageKey(String? key) {
    for (final variant in IrodoriModelVariant.values) {
      if (variant.storageKey == key) return variant;
    }
    return IrodoriModelVariant.v3;
  }
}
