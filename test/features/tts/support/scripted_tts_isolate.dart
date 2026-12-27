import 'dart:async';
import 'dart:typed_data';

import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_isolate.dart';

/// A TTS worker that answers every request at once, except where a test asks
/// for something else: a failing load, a sentence that fails, one that stays
/// pending, or one that kills the worker.
class ScriptedTtsIsolate implements TtsIsolate {
  ScriptedTtsIsolate({
    this.loadError,
    this.failures = const {},
    this.pending = const {},
    this.deadly = const {},
    this.onSynthesize,
    this.onLoad,
    this.loadPending = false,
    this.exit,
    this.sampleRate = 24000,
  });

  /// The rate of the audio it answers with.
  final int sampleRate;

  /// Why the model load fails, or null for one that succeeds.
  String? loadError;

  /// Sentences that fail, with the engine's reason.
  final Map<String, String?> failures;

  /// Sentences never answered, until [fail] or an abort.
  final Set<String> pending;

  /// Sentences during which the worker dies.
  final Set<String> deadly;

  /// Called as each sentence is asked for, before it is answered.
  final void Function(String text)? onSynthesize;

  /// Called as each load is asked for, before it is answered.
  void Function()? onLoad;

  /// Leaves loads unanswered, until an abort.
  final bool loadPending;

  /// Holds [dispose] until it completes, as a worker busy in native code does.
  final Future<void>? exit;

  final _responses = StreamController<TtsIsolateResponse>.broadcast();
  final spoken = <String>[];
  final captions = <String?>[];
  final references = <String?>[];
  int loads = 0;
  int aborts = 0;
  bool disposed = false;
  bool _died = false;

  void _answer(TtsIsolateResponse response) => scheduleMicrotask(() {
    if (!_responses.isClosed) _responses.add(response);
  });

  /// Fails the pending sentence.
  void fail(String? reason) => _answer(
    SynthesisResultResponse(audio: null, sampleRate: sampleRate, error: reason),
  );

  /// Answers the pending load.
  void finishLoad() => _answer(ModelLoadedResponse(success: true));

  /// Answers the pending sentence.
  void succeed() => _answer(
    SynthesisResultResponse(
      audio: Float32List.fromList([0.1, 0.2, 0.3]),
      sampleRate: sampleRate,
    ),
  );

  @override
  Stream<TtsIsolateResponse> get responses => _responses.stream;

  @override
  int? debugAbortHandleAddressFor(TtsAbortFamily family) => null;

  @override
  Future<void> spawn() async {}

  @override
  void loadModel(
    String modelDir, {
    required TtsEngineType engineType,
    int nThreads = 4,
    String? dicDir,
    double? lengthScale,
    double? noiseScale,
    double? noiseW,
    bool durationCorrection = false,
    IrodoriRuntime irodoriRuntime = IrodoriRuntime.audioCpp,
    String? referenceTempDir,
    bool irodoriAcceptsGuidance = false,
    String? irodoriCodecDecoder,
  }) {
    loads++;
    onLoad?.call();
    if (loadPending) return;
    _answer(ModelLoadedResponse(success: loadError == null, error: loadError));
  }

  @override
  void synthesize(
    String text, {
    String? refWavPath,
    String? caption,
    double? speakerGuidanceScale,
    double? captionGuidanceScale,
    int? numInferenceSteps,
  }) {
    spoken.add(text);
    references.add(refWavPath);
    captions.add(caption);
    onSynthesize?.call(text);
    if (pending.contains(text)) return;
    if (deadly.contains(text)) {
      _died = true;
      _answer(WorkerDiedResponse('worker crashed'));
      return;
    }
    if (failures.containsKey(text)) {
      fail(failures[text]);
      return;
    }
    _answer(
      SynthesisResultResponse(
        audio: Float32List.fromList([0.1, 0.2, 0.3]),
        sampleRate: sampleRate,
      ),
    );
  }

  @override
  void abort() => aborts++;

  @override
  Future<void> dispose() async {
    await exit;
    disposed = true;
    await _responses.close();
  }

  @override
  void debugCrashWorker() {}

  @override
  bool get hasWorkerDied => _died;
}

/// Waits until [condition] holds, so a test can act at a known point of work
/// that goes through the database.
Future<void> waitUntil(bool Function() condition) async {
  for (var i = 0; i < 1000 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  if (!condition()) throw StateError('timed out waiting for the condition');
}
