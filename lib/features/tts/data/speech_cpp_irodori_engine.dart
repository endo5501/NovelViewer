import 'dart:ffi';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'irodori_audio_join.dart';
import 'irodori_sentence_splitter.dart';
import 'mp3_decoder.dart';
import 'irodori_synthesis_engine.dart';
import 'speech_cpp_native_bindings.dart';
import 'tts_engine.dart';

/// Thrown when a synthesis stops because an abort was asked for, so that a
/// caller can tell it apart from a failure.
class TtsSynthesisCancelledException extends TtsEngineException {
  const TtsSynthesisCancelledException() : super('Irodori synthesis cancelled');
}

/// What [SpeechCppIrodoriEngine] needs of a loaded speech.cpp model.
///
/// An interface so the engine's own rules — voices, captions, pieces, aborts
/// — are exercised without the native library.
abstract interface class SpeechCppIrodoriModel {
  int get sampleRate;

  void addVoice(String name, String path);

  /// Speaks one request of [text] with the [strings], [ints] and [floats]
  /// options, set by name, stopping once [shouldStop] answers true.
  SpeechCppSynthesis synthesize(
    String text, {
    required Map<String, String> strings,
    required Map<String, int> ints,
    required Map<String, double> floats,
    required bool Function() shouldStop,
  });

  void dispose();
}

/// Irodori-TTS on speech.cpp: v4.1 Small MF on iOS and v5 Small on the
/// desktop and iOS (`irodori-speech-cpp-engine`).
///
/// It answers the synthesis calls audio.cpp's [IrodoriTtsEngine] answers, so
/// the worker can run either:
/// - a reference voice is added to the model once per load and reused; an MP3
///   is first converted to a temporary WAVE by [convertMp3], which is deleted
///   once the voice is added (`mp3-reference-decoding`);
/// - a caption is sent as speech.cpp's `instructions`;
/// - a sentence longer than [maxPieceLength] is spoken in pieces cut at its
///   commas, with one seed, and joined with a pause of at least
///   [minPauseSeconds];
/// - the guidance scales and the step count are used only by a model that
///   accepts them (v5): MF folded the guidance into its training, and
///   speech.cpp refuses those options for it. Even then a scale is sent only
///   when it has something to guide, since speech.cpp refuses one that does
///   not;
/// - a model that reads `[...]` and `<...>` in the text as tags (v5) is given
///   the text with those brackets replaced, so a novel's brackets are read as
///   text rather than as instructions.
///
/// Aborting reads the flag at the address the worker is given
/// (`SpeechCppAbortHandle`), at each sampler step and decoded window. The
/// flag belongs to the caller and outlives this engine, so [abort] and
/// [resetAbort] stay safe after [dispose].
class SpeechCppIrodoriEngine implements IrodoriSynthesisEngine {
  SpeechCppIrodoriEngine({
    required SpeechCppIrodoriModel Function(String ggufPath) loadModelAt,
    String Function(String mp3Path)? convertMp3,
    this.maxPieceLength = irodoriMaxPieceLength,
    this.minPauseSeconds = irodoriMinCommaPauseSeconds,
    Random? random,
  }) : _loadModelAt = loadModelAt,
       _convertMp3 = convertMp3,
       _random = random ?? Random();

  /// Loads models through the speech.cpp framework the app embeds.
  factory SpeechCppIrodoriEngine.open({
    String Function(String mp3Path)? convertMp3,
  }) {
    final bindings = SpeechCppNativeBindings.open();
    return SpeechCppIrodoriEngine(
      loadModelAt: (path) => _NativeModel(SpeechCppModel.load(bindings, path)),
      convertMp3: convertMp3,
    );
  }

  final SpeechCppIrodoriModel Function(String ggufPath) _loadModelAt;

  /// Writes an MP3 as a WAVE file and returns its path. Null where MP3
  /// references are not offered.
  final String Function(String mp3Path)? _convertMp3;
  final Random _random;
  final int maxPieceLength;
  final double minPauseSeconds;

  SpeechCppIrodoriModel? _model;
  Pointer<Int32> _abortFlag = nullptr;

  /// Voice names by reference path, for the loaded model only: speech.cpp
  /// keeps a voice with the model it was added to.
  final _voices = <String, String>{};

  @override
  bool get isLoaded => _model != null;

  /// Whether the loaded model takes the guidance scales and the step count.
  bool _acceptsGuidance = false;

  /// Whether the loaded model reads brackets in its text as tags.
  bool _readsTextTags = false;

  /// Loads the GGUF at [ggufPath], replacing any model loaded before, and
  /// reads aborts from the 32-bit flag at [abortHandleAddress] (0 for none).
  ///
  /// [acceptsGuidance] and [readsTextTags] are the variant's
  /// (`irodori-model-variant`): properties of the model, so they come with
  /// the load rather than with each request.
  void loadModel(
    String ggufPath, {
    required int abortHandleAddress,
    required bool acceptsGuidance,
    required bool readsTextTags,
  }) {
    dispose();
    _abortFlag = Pointer<Int32>.fromAddress(abortHandleAddress);
    _acceptsGuidance = acceptsGuidance;
    _readsTextTags = readsTextTags;
    try {
      _model = _loadModelAt(ggufPath);
    } on SpeechCppException catch (e) {
      throw TtsEngineException('Failed to load Irodori-TTS model: $e');
    }
  }

  @override
  TtsSynthesisResult synthesize(
    String text, {
    String? refWavPath,
    String? caption,
    required double speakerGuidanceScale,
    required double captionGuidanceScale,
    required int numInferenceSteps,
  }) {
    final model = _model;
    if (model == null) {
      throw const TtsEngineException('Irodori-TTS model not loaded');
    }

    final hasVoice = refWavPath != null && refWavPath.isNotEmpty;
    // speech.cpp strips the instructions, then refuses a caption scale with
    // nothing left to guide, so a blank memo is no caption.
    final hasCaption = caption != null && caption.trim().isNotEmpty;
    final strings = {
      'voice': hasVoice ? _voiceFor(model, refWavPath) : 'none',
      if (hasCaption) 'instructions': caption,
    };
    // One seed for every piece, so the pieces of a sentence come from the
    // same draw. speech.cpp takes 0 to 2^53 - 1.
    final ints = {
      'seed': _random.nextInt(1 << 32),
      if (_acceptsGuidance) 'steps': numInferenceSteps,
    };
    final floats = {
      if (_acceptsGuidance && hasVoice)
        'cfg_scale_speaker': speakerGuidanceScale,
      if (_acceptsGuidance && hasCaption)
        'cfg_scale_instructions': captionGuidanceScale,
    };
    final spoken = _readsTextTags ? replaceTextTagBrackets(text) : text;

    final pieces = <Float32List>[];
    for (final piece in splitAtCommas(spoken, maxLength: maxPieceLength)) {
      if (_abortRequested()) throw const TtsSynthesisCancelledException();
      final SpeechCppSynthesis outcome;
      try {
        outcome = model.synthesize(
          piece,
          strings: strings,
          ints: ints,
          floats: floats,
          shouldStop: _abortRequested,
        );
      } on SpeechCppException catch (e) {
        throw TtsEngineException('Irodori synthesis failed for "$piece": $e');
      }
      switch (outcome) {
        case SpeechCppAudio(:final samples):
          pieces.add(samples);
        case SpeechCppCancelled():
          throw const TtsSynthesisCancelledException();
      }
    }
    if (pieces.isEmpty || pieces.every((p) => p.isEmpty)) {
      throw const TtsEngineException('No audio data generated');
    }
    return TtsSynthesisResult(
      audio: joinWithPause(
        pieces,
        sampleRate: model.sampleRate,
        minPauseSeconds: minPauseSeconds,
      ),
      sampleRate: model.sampleRate,
    );
  }

  String _voiceFor(SpeechCppIrodoriModel model, String path) {
    final known = _voices[path];
    if (known != null) return known;
    final name = 'ref${_voices.length}';
    final isMp3 = path.toLowerCase().endsWith('.mp3');
    final source = isMp3 ? _wavFromMp3(path) : path;
    try {
      model.addVoice(name, source);
    } on SpeechCppException catch (e) {
      throw TtsEngineException('Irodori reference voice "$path" failed: $e');
    } finally {
      // speech.cpp holds the voice once it is added, so the WAVE written for
      // an MP3 is not needed whether or not it was taken.
      if (isMp3) _deleteQuietly(source);
    }
    _voices[path] = name;
    return name;
  }

  String _wavFromMp3(String path) {
    final convert = _convertMp3;
    if (convert == null) {
      throw TtsEngineException(
        'Irodori reference voice "$path" failed: MP3 is not supported here',
      );
    }
    try {
      return convert(path);
    } on Mp3DecodeException catch (e) {
      throw TtsEngineException('Irodori reference voice "$path" failed: $e');
    } on Mp3DecoderUnavailableException catch (e) {
      throw TtsEngineException('Irodori reference voice "$path" failed: $e');
    } on FileSystemException catch (e) {
      throw TtsEngineException('Irodori reference voice "$path" failed: $e');
    }
  }

  static void _deleteQuietly(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException {
      // Already gone; nothing is left behind either way.
    }
  }

  bool _abortRequested() => _abortFlag != nullptr && _abortFlag.value != 0;

  /// Sets the abort flag. The worker isolate rarely calls this itself; the
  /// main isolate writes the same flag through its handle.
  @override
  void abort() {
    if (_abortFlag != nullptr) _abortFlag.value = 1;
  }

  /// Clears the abort flag so the next synthesis runs.
  @override
  void resetAbort() {
    if (_abortFlag != nullptr) _abortFlag.value = 0;
  }

  /// Frees the model. The abort flag is the caller's and is left alone.
  @override
  void dispose() {
    _model?.dispose();
    _model = null;
    _voices.clear();
  }
}

/// [text] with the brackets v5 reads as tags replaced by CJK brackets it
/// does not (irodori-v5-speech-cpp design D6).
///
/// Full-width brackets are replaced too, since v5 may fold them to ASCII
/// before reading tags; `〈〉` do not fold to `<>`. Each bracket becomes one
/// character, so the cuts at commas fall where they would without it.
String replaceTextTagBrackets(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    buffer.write(switch (rune) {
      0x5B || 0xFF3B => '（', // [ ［
      0x5D || 0xFF3D => '）', // ] ］
      0x3C || 0xFF1C => '〈', // < ＜
      0x3E || 0xFF1E => '〉', // > ＞
      _ => String.fromCharCode(rune),
    });
  }
  return buffer.toString();
}

class _NativeModel implements SpeechCppIrodoriModel {
  _NativeModel(this._model);

  final SpeechCppModel _model;

  @override
  int get sampleRate => _model.sampleRate;

  @override
  void addVoice(String name, String path) => _model.addVoice(name, path);

  @override
  SpeechCppSynthesis synthesize(
    String text, {
    required Map<String, String> strings,
    required Map<String, int> ints,
    required Map<String, double> floats,
    required bool Function() shouldStop,
  }) {
    final request = _model.newRequest(
      text,
      strings: strings,
      ints: ints,
      floats: floats,
    );
    try {
      return request.synthesize(shouldStop: shouldStop);
    } finally {
      request.dispose();
    }
  }

  @override
  void dispose() => _model.dispose();
}
