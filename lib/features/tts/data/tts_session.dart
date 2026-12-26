import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'irodori_model_variant.dart';
import 'package:novel_viewer/shared/utils/temp_directory_utils.dart';
import 'package:path/path.dart' as p;

import 'irodori_model_spec_installer.dart';
import 'tts_engine_type.dart';
import 'tts_isolate.dart';
import '../domain/tts_engine_config.dart';

/// Owns the model-load and synthesis lifecycle for a single TTS pipeline.
///
/// One controller instance owns one [TtsSession] for its lifetime: the
/// session holds the isolate subscription, the in-flight synthesis completer,
/// and the abort wiring. Extracting this state out of the controller removes
/// a class of "are these two booleans in sync?" bugs that previously lived
/// in both the streaming and edit controllers.
class TtsSession {
  TtsSession({
    required TtsIsolate isolate,
    Logger? logger,
    Duration modelLoadTimeout = const Duration(seconds: 120),
    IrodoriModelSpecInstaller? irodoriSpecInstaller,
    Future<Directory> Function() temporaryDirectory = ensureTemporaryDirectory,
  }) : _isolate = isolate,
       _temporaryDirectory = temporaryDirectory,
       _log = logger ?? Logger('tts.session'),
       _irodoriSpecInstaller =
           irodoriSpecInstaller ?? IrodoriModelSpecInstaller(),
       _modelLoadTimeout = modelLoadTimeout;

  final TtsIsolate _isolate;
  final Logger _log;
  final IrodoriModelSpecInstaller _irodoriSpecInstaller;

  /// Where speech.cpp's worker writes an MP3 reference as a WAVE. Found here
  /// because the worker isolate cannot reach path_provider (design D4).
  final Future<Directory> Function() _temporaryDirectory;

  /// Backstop for a worker that stays alive but never replies (e.g. stuck in a
  /// native load). Worker *death* is handled deterministically via
  /// [WorkerDiedResponse]; this only covers the no-response-no-death case.
  final Duration _modelLoadTimeout;

  bool _modelLoaded = false;
  bool _isolateSpawned = false;
  Object? _loadedKey;
  Completer<SynthesisResultResponse?>? _activeSynthesisCompleter;
  Completer<bool>? _activeModelLoadCompleter;
  bool _disposed = false;
  String? _lastSynthesisError;
  String? _lastModelLoadError;

  /// Why the worker died, kept so that a load attempted afterwards — which
  /// fails fast without any response to read — can still say why.
  String? _workerDeathReason;
  StreamSubscription<TtsIsolateResponse>? _deathWatch;

  bool get modelLoaded => _modelLoaded;

  /// The temporary directory, or null when it cannot be found. The model is
  /// loaded either way: only an MP3 reference needs it, and that one then
  /// fails with its own error when it is used.
  Future<String?> _referenceTempDir() async {
    try {
      return (await _temporaryDirectory()).path;
    } catch (e) {
      _log.warning('No temporary directory for MP3 references: $e');
      return null;
    }
  }

  bool get disposed => _disposed;

  /// Whether the worker ended on its own. Nothing works in this session after
  /// that.
  bool get workerDied => _isolate.hasWorkerDied;

  /// Why the most recent [synthesize] failed, or `null` if it succeeded or the
  /// failure carried no explanation.
  ///
  /// [synthesize] keeps returning `null` on failure — callers that only branch
  /// on that are unaffected — but the native message is no longer log-only, so
  /// the UI can tell the user *which* file it could not read instead of a bare
  /// "synthesis failed".
  String? get lastSynthesisError => _lastSynthesisError;

  /// Why the most recent [ensureModelLoaded] failed, or `null` if it succeeded,
  /// was aborted, or failed without an explanation. Like [lastSynthesisError],
  /// it lets the failure notice say what went wrong — a missing native
  /// library, an unreadable model — rather than only that generation failed.
  String? get lastModelLoadError => _lastModelLoadError;

  /// Loads the model corresponding to [config]. Successive calls with the
  /// same config are no-ops. Returns `true` if the model was (or is)
  /// loaded, `false` if the load failed or was aborted.
  Future<bool> ensureModelLoaded(TtsEngineConfig config) async {
    if (_disposed) {
      throw StateError('TtsSession.ensureModelLoaded after dispose()');
    }
    // Cleared before any exit path, so a later failure never reports an
    // earlier load's reason.
    _lastModelLoadError = null;
    // The worker already died: the one-shot WorkerDiedResponse will not replay,
    // so fail fast instead of short-circuiting to a stale `true` or awaiting a
    // reply that never comes (F144 follow-up).
    if (_isolate.hasWorkerDied) {
      _log.warning('ensureModelLoaded skipped; worker already died');
      _lastModelLoadError = _workerDeathReason == null
          ? 'TTS worker is no longer running'
          : 'TTS worker is no longer running: $_workerDeathReason';
      return false;
    }
    if (_modelLoaded && _loadedKey == config.modelLoadKey) return true;

    if (!_isolateSpawned) {
      try {
        await _isolate.spawn();
      } catch (e) {
        // The worker died before delivering its SendPort. Surface as a load
        // failure rather than propagating or hanging.
        _log.warning('TTS isolate spawn failed: $e');
        _lastModelLoadError = 'TTS isolate spawn failed: $e';
        return false;
      }
      _isolateSpawned = true;
      _deathWatch = _isolate.responses.listen((response) {
        if (response is WorkerDiedResponse) {
          _workerDeathReason = response.error;
        }
      });
    }

    final completer = Completer<bool>();
    _activeModelLoadCompleter = completer;
    // Per-call subscription so a stale response from a previous (aborted)
    // load on the broadcast stream cannot complete this call's completer.
    final sub = _isolate.responses.listen((response) {
      if (completer.isCompleted) return;
      if (response is ModelLoadedResponse) {
        if (response.error != null) {
          _log.warning('Model load failed: ${response.error}');
          if (!response.success) _lastModelLoadError = response.error;
        }
        completer.complete(response.success);
      } else if (response is WorkerDiedResponse) {
        // The worker terminated; the load will never reply. Resolve to false
        // instead of hanging forever (F144).
        _log.warning('Model load aborted; worker died: ${response.error}');
        _lastModelLoadError = response.error;
        completer.complete(false);
      }
    });

    try {
      switch (config) {
        case Qwen3EngineConfig():
          _isolate.loadModel(
            config.modelDir,
            engineType: TtsEngineType.qwen3,
            languageId: config.languageId,
            embeddingCacheDir: config.embeddingCacheDir,
          );
        case PiperEngineConfig():
          _isolate.loadModel(
            config.modelDir,
            engineType: TtsEngineType.piper,
            dicDir: config.dicDir,
            lengthScale: config.lengthScale,
            noiseScale: config.noiseScale,
            noiseW: config.noiseW,
          );
        case IrodoriEngineConfig():
          // refWavPath / guidance scales / steps / caption are synthesis-time
          // parameters (design D8), so only modelDir is needed at load time.
          // modelDir already encodes the selected variant (each variant has
          // its own GGUF directory), matching
          // modelLoadKey = (type, modelDir, variant).
          //
          // audio.cpp validates request options against the contract embedded
          // in the GGUF, which predates duration_correction. Writing the
          // runtime's own contract beside the model overrides it. Done on every
          // load so an older copy can never outlive an engine update.
          // speech.cpp reads no such contract, and it loads a file where
          // audio.cpp loads a directory.
          final runtime = config.variant.runtime;
          if (runtime == IrodoriRuntime.audioCpp) {
            await _irodoriSpecInstaller.install(config.modelDir);
          }
          // audio.cpp reads MP3 itself; speech.cpp is given a WAVE written
          // from it.
          final referenceTempDir = runtime == IrodoriRuntime.speechCpp
              ? await _referenceTempDir()
              : null;
          // Duration correction is the exception to load-time minimalism: it is
          // calibrated per variant, so it travels with the load rather than
          // with each request.
          _isolate.loadModel(
            switch (runtime) {
              IrodoriRuntime.audioCpp => config.modelDir,
              IrodoriRuntime.speechCpp => p.join(
                config.modelDir,
                config.variant.ggufFileName,
              ),
            },
            engineType: TtsEngineType.irodori,
            durationCorrection: config.variant.needsDurationCorrection,
            irodoriRuntime: config.variant.runtime,
            referenceTempDir: referenceTempDir,
            irodoriAcceptsGuidance: config.variant.acceptsGuidance,
            irodoriCodecDecoder: config.variant.codecDecoder,
          );
      }
      final success = await completer.future.timeout(
        _modelLoadTimeout,
        onTimeout: () {
          _log.warning(
            'Model load timed out after $_modelLoadTimeout; '
            'worker may be stuck',
          );
          _lastModelLoadError = 'Model load timed out after $_modelLoadTimeout';
          return false;
        },
      );
      _modelLoaded = success;
      _loadedKey = success ? config.modelLoadKey : null;
      return success;
    } finally {
      _activeModelLoadCompleter = null;
      await sub.cancel();
    }
  }

  /// Sends a synthesis request and resolves with the result, or `null` on
  /// engine error / abort. Only one synthesize may be in flight at a time.
  Future<SynthesisResultResponse?> synthesize({
    required String text,
    String? refWavPath,
    String? caption,
    double? speakerGuidanceScale,
    double? captionGuidanceScale,
    int? numInferenceSteps,
  }) async {
    if (_disposed) {
      throw StateError('TtsSession.synthesize after dispose()');
    }
    // Cleared before ANY exit path, including the fail-fast below - otherwise
    // that path would report the previous call's reason for this failure.
    _lastSynthesisError = null;
    // The worker already died: a fresh listener would never see the one-shot
    // WorkerDiedResponse and synthesize has no timeout, so fail fast (F144
    // follow-up) instead of hanging on a reply that never comes.
    if (_isolate.hasWorkerDied) {
      _log.warning('synthesize skipped; worker already died');
      return null;
    }
    final completer = Completer<SynthesisResultResponse?>();
    _activeSynthesisCompleter = completer;
    final sub = _isolate.responses.listen((response) {
      if (completer.isCompleted) return;
      if (response is SynthesisResultResponse) {
        if (response.error != null || response.audio == null) {
          if (response.error != null) {
            _log.warning('Synthesis failed: ${response.error}');
            _lastSynthesisError = response.error;
          }
          completer.complete(null);
        } else {
          completer.complete(response);
        }
      } else if (response is WorkerDiedResponse) {
        // The worker terminated; this synthesis will never reply. Resolve to
        // null instead of hanging forever (F144).
        _log.warning('Synthesis aborted; worker died: ${response.error}');
        _lastSynthesisError = response.error;
        completer.complete(null);
      }
    });

    try {
      _isolate.synthesize(
        text,
        refWavPath: refWavPath,
        caption: caption,
        speakerGuidanceScale: speakerGuidanceScale,
        captionGuidanceScale: captionGuidanceScale,
        numInferenceSteps: numInferenceSteps,
      );
      return await completer.future;
    } finally {
      _activeSynthesisCompleter = null;
      await sub.cancel();
    }
  }

  /// Aborts any in-progress operation. Idempotent.
  void abort() {
    _isolate.abort();
    final modelLoad = _activeModelLoadCompleter;
    if (modelLoad != null && !modelLoad.isCompleted) {
      modelLoad.complete(false);
    }
    _activeModelLoadCompleter = null;
    final synth = _activeSynthesisCompleter;
    if (synth != null && !synth.isCompleted) {
      synth.complete(null);
    }
    _activeSynthesisCompleter = null;
  }

  Future<void>? _disposal;

  /// Every caller waits for the worker to end, not only the first: what
  /// follows may load another model, or let the process exit.
  Future<void> dispose() => _disposal ??= _dispose();

  Future<void> _dispose() async {
    _disposed = true;
    await _deathWatch?.cancel();
    _deathWatch = null;
    abort();
    if (_isolateSpawned) {
      try {
        await _isolate.dispose();
      } catch (e, st) {
        _log.warning('TtsIsolate dispose threw', e, st);
      }
    }
    _isolateSpawned = false;
    _modelLoaded = false;
    _loadedKey = null;
  }
}
