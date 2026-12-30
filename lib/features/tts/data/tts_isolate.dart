import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:logging/logging.dart';

import 'mp3_decoder.dart';
import 'mp3_reference_converter.dart';
import 'piper_tts_engine.dart';
import 'speech_cpp_irodori_engine.dart';
import 'tts_synthesis_result.dart';
import 'tts_engine_type.dart';

final _log = Logger('tts.isolate');

/// The abort flag of one [TtsIsolate] session. Its lifetime is independent of
/// any loaded model, so the main isolate can signal abort at any time,
/// including during a model reload, without touching freed memory.
abstract class TtsAbortHandle {
  /// Native address of the flag, passed to the worker so the engine can read
  /// it while it synthesizes.
  int get address;

  /// Set the abort flag. Safe to call from any isolate at any time.
  void abort();

  /// Release the flag. Called only after the worker has terminated.
  void free();
}

/// Creates the abort handle of a session. Injectable for tests.
typedef TtsAbortHandleFactory = TtsAbortHandle Function();

/// One 32-bit word the main isolate allocates, which the worker's speech.cpp
/// callbacks read at each sampler step and decoded window
/// (`SpeechCppSynthesisRun`). Piper reads no flag.
///
/// speech.cpp has no abort handle of its own, and cancelling a request from
/// here would race the worker freeing it, so the flag is plain memory no
/// library owns. That also makes it available in a build without speech_cpp.
///
/// `dart:ffi` has no atomics. Correctness rests on an aligned 32-bit store
/// here and an aligned 32-bit load on the worker, which arm64 and x86-64 never
/// tear; a store the worker sees late costs one more sampler step at most.
/// An abort that lands between the worker's reset and the next synthesis would
/// be lost, which the controllers prevent by not sending another synthesis
/// after stopping.
class TtsAbortFlag implements TtsAbortHandle {
  TtsAbortFlag._(this._flag);

  factory TtsAbortFlag.allocate() => TtsAbortFlag._(calloc<Int32>());

  final Pointer<Int32> _flag;

  @override
  int get address => _flag.address;

  @override
  void abort() => _flag.value = 1;

  @override
  void free() => calloc.free(_flag);
}

/// An isolate-owned copy of [audio] holding exactly its samples, to send to
/// the main isolate.
///
/// Routed through [TransferableTypedData] only to obtain that copy:
/// materialize() runs on the sending side and copies the bytes out eagerly.
/// The copy covers the view's own range, not its whole buffer: an engine may
/// answer a view on a larger buffer, whose unused tail would otherwise reach
/// playback as trailing samples.
Float32List copyAudioForTransfer(Float32List audio) =>
    TransferableTypedData.fromList([
      audio.buffer.asByteData(audio.offsetInBytes, audio.lengthInBytes),
    ]).materialize().asFloat32List();

// Messages sent to the TTS isolate

sealed class TtsIsolateMessage {}

class LoadModelMessage extends TtsIsolateMessage {
  LoadModelMessage({
    required this.modelDir,
    required this.engineType,
    this.dicDir,
    this.lengthScale,
    this.noiseScale,
    this.noiseW,
    this.abortHandleAddress = 0,
    this.referenceTempDir,
  });
  // The model file for Irodori-TTS and Piper alike.
  final String modelDir;
  final TtsEngineType engineType;
  // Native address of the session's abort flag (0 = none), which the engine
  // checks while it synthesizes. Piper ignores it.
  final int abortHandleAddress;
  // Piper-specific
  final String? dicDir;
  final double? lengthScale;
  final double? noiseScale;
  final double? noiseW;
  // Irodori-specific: where an MP3 reference is written as a WAVE before
  // speech.cpp takes it. Null leaves MP3 references unsupported.
  final String? referenceTempDir;
}

class SynthesizeMessage extends TtsIsolateMessage {
  SynthesizeMessage({required this.text, this.refWavPath, this.caption});
  final String text;
  // Irodori-only synthesis-time parameters, ignored by Piper. Changing them
  // must NOT reload the model (they are absent from modelLoadKey).
  final String? refWavPath;
  final String? caption;
}

class DisposeMessage extends TtsIsolateMessage {
  DisposeMessage();
}

/// Test-only message that forces the worker Isolate to terminate with an
/// uncaught error, used to exercise [TtsIsolate]'s death-detection path
/// without a native crash.
class _CrashMessage extends TtsIsolateMessage {}

// Responses from the TTS isolate

sealed class TtsIsolateResponse {}

class ModelLoadedResponse extends TtsIsolateResponse {
  ModelLoadedResponse({required this.success, this.error});
  final bool success;
  final String? error;
}

class SynthesisResultResponse extends TtsIsolateResponse {
  SynthesisResultResponse({
    required this.audio,
    required this.sampleRate,
    this.error,
  });
  final Float32List? audio;
  final int sampleRate;
  final String? error;
}

/// Signals that the worker Isolate terminated abnormally (uncaught error or an
/// unexpected exit) outside of [TtsIsolate.dispose]. Emitted on the broadcast
/// response stream so any in-flight [TtsSession] operation can resolve
/// deterministically instead of waiting forever (fixes the F144 hang).
class WorkerDiedResponse extends TtsIsolateResponse {
  WorkerDiedResponse(this.error);

  /// Human-readable reason for the death (uncaught error string or exit note).
  final String error;
}

class TtsIsolate {
  TtsIsolate({TtsAbortHandleFactory? abortHandleFactory})
    : _abortHandleFactory = abortHandleFactory ?? TtsAbortFlag.allocate;

  final TtsAbortHandleFactory _abortHandleFactory;

  Isolate? _isolate;
  SendPort? _sendPort;
  ReceivePort? _receivePort;
  ReceivePort? _errorPort;
  ReceivePort? _exitPort;
  final _responseController = StreamController<TtsIsolateResponse>.broadcast();

  /// Set once [dispose] begins, so the spawn-registered error/exit listeners
  /// do not mistake a graceful shutdown for an abnormal worker death.
  bool _disposing = false;

  /// Set once a [WorkerDiedResponse] has been emitted, so a single death that
  /// fires both the error and exit listeners is reported only once.
  bool _workerDeathSignaled = false;

  /// True once the worker Isolate is known to have terminated (either via a
  /// detected abnormal death or a graceful exit). Lets [dispose] skip the
  /// graceful-shutdown wait when the worker is already gone.
  bool _workerExited = false;

  /// Completes with the worker's [SendPort] during [spawn]. Held as a field so
  /// [_handleWorkerDeath] can error-complete it if the worker dies before
  /// delivering its port, preventing spawn() from awaiting forever.
  Completer<SendPort>? _spawnCompleter;

  /// True once an abnormal worker death has been observed. Lets callers
  /// fail fast instead of issuing work to a dead worker (the one-shot
  /// [WorkerDiedResponse] does not replay on the broadcast stream).
  bool get hasWorkerDied => _workerDeathSignaled;

  /// Created once at [spawn] and freed only after the worker isolate has
  /// terminated, so its address is stable across model reloads and [abort]
  /// never touches freed memory.
  TtsAbortHandle? _abortHandle;

  /// Native address of the abort handle, null while there is none. Exposed for
  /// tests.
  int? get debugAbortHandleAddress => _abortHandle?.address;

  /// Timeout for graceful shutdown before force-killing the isolate.
  static const _disposeTimeout = Duration(seconds: 2);

  Stream<TtsIsolateResponse> get responses => _responseController.stream;

  Future<void> spawn() async {
    // Create the abort handle before spawning the worker so its address is
    // available for the very first loadModel and for abort() at any time.
    _abortHandle = _abortHandleFactory();

    try {
      _receivePort = ReceivePort();

      final completer = Completer<SendPort>();
      _spawnCompleter = completer;

      _receivePort!.listen((message) {
        if (message is SendPort) {
          if (!completer.isCompleted) completer.complete(message);
        } else if (message is TtsIsolateResponse) {
          _responseController.add(message);
        }
      });

      // Detect abnormal worker termination. A fatal uncaught error in the
      // worker fires onError (and, since spawned isolates are errorsAreFatal by
      // default, also onExit). These MUST be wired via Isolate.spawn's onError/
      // onExit arguments — not addErrorListener after spawn — so they are armed
      // atomically when the isolate starts. A post-spawn registration would
      // miss a worker that dies before delivering its SendPort, leaving spawn()
      // awaiting forever (the F144 hang, at spawn time).
      _errorPort = ReceivePort();
      _errorPort!.listen((message) {
        // onError delivers [errorString, stackTraceString].
        final reason = (message is List && message.isNotEmpty)
            ? message.first.toString()
            : message.toString();
        _handleWorkerDeath(reason);
      });

      _exitPort = ReceivePort();
      _exitPort!.listen((_) {
        _handleWorkerDeath('worker isolate exited unexpectedly');
      });

      _isolate = await Isolate.spawn(
        _isolateEntryPoint,
        _receivePort!.sendPort,
        onError: _errorPort!.sendPort,
        onExit: _exitPort!.sendPort,
      );

      _sendPort = await completer.future;
      _spawnCompleter = null;
    } catch (_) {
      // Spawning failed (or the worker died before delivering its SendPort);
      // release the handle we just created so it is not leaked when
      // the caller treats spawn() failure as "nothing was started".
      _spawnCompleter = null;
      _abortHandle?.free();
      _abortHandle = null;
      _receivePort?.close();
      _receivePort = null;
      _errorPort?.close();
      _errorPort = null;
      _exitPort?.close();
      _exitPort = null;
      _isolate = null;
      rethrow;
    }
  }

  /// Reports an abnormal worker termination by emitting a single
  /// [WorkerDiedResponse] on the response stream. Idempotent and suppressed
  /// during [dispose] (a graceful exit is not a death).
  void _handleWorkerDeath(String reason) {
    if (_disposing || _workerDeathSignaled) return;
    _workerDeathSignaled = true;
    _workerExited = true;
    // No further sends can reach a dead worker; null the port so callers and
    // dispose() do not attempt to message it.
    _sendPort = null;
    // If the worker died before delivering its SendPort, unblock spawn() so it
    // does not await forever (which would reintroduce the F144 hang at spawn
    // time). spawn()'s catch handles the resulting cleanup.
    final spawnCompleter = _spawnCompleter;
    if (spawnCompleter != null && !spawnCompleter.isCompleted) {
      spawnCompleter.completeError(
        StateError('TTS worker died during spawn: $reason'),
      );
    }
    _log.warning('TTS worker terminated abnormally: $reason');
    if (!_responseController.isClosed) {
      _responseController.add(WorkerDiedResponse(reason));
    }
  }

  /// Test-only: forces the worker Isolate to terminate with an uncaught error,
  /// exercising the death-detection path. No-op if not spawned.
  void debugCrashWorker() {
    _sendPort?.send(_CrashMessage());
  }

  void loadModel(
    String modelDir, {
    required TtsEngineType engineType,
    String? dicDir,
    double? lengthScale,
    double? noiseScale,
    double? noiseW,
    String? referenceTempDir,
  }) {
    _sendPort?.send(
      LoadModelMessage(
        modelDir: modelDir,
        engineType: engineType,
        dicDir: dicDir,
        lengthScale: lengthScale,
        noiseScale: noiseScale,
        noiseW: noiseW,
        referenceTempDir: referenceTempDir,
        abortHandleAddress: _abortHandle?.address ?? 0,
      ),
    );
  }

  void synthesize(String text, {String? refWavPath, String? caption}) {
    _sendPort?.send(
      SynthesizeMessage(text: text, refWavPath: refWavPath, caption: caption),
    );
  }

  /// Abort any in-progress synthesis by setting the abort flag directly. This
  /// bypasses the worker isolate's event loop, which is blocked during
  /// synthesis. A flag set while nothing runs is harmless: the start of the
  /// next synthesis clears it.
  void abort() => _abortHandle?.abort();

  Future<void> dispose() async {
    // Suppress the spawn-registered death listeners: the exit we are about to
    // trigger is graceful, not an abnormal death.
    _disposing = true;
    final isolate = _isolate;
    // If the worker already terminated abnormally (death path), it is a
    // Dart-level death with no native call in flight, so the handle is safe to
    // free without waiting — and there is no live worker to message.
    var workerExited = _workerExited;
    if (isolate != null && !_workerExited) {
      // Abort any in-progress synthesis so the worker Isolate's event loop
      // becomes responsive to DisposeMessage, which frees the model.
      abort();

      // Listen for isolate exit to know when it has terminated
      final exitPort = ReceivePort();
      isolate.addOnExitListener(exitPort.sendPort);

      // Send DisposeMessage so the isolate can clean up native resources
      _sendPort?.send(DisposeMessage());

      // Wait for isolate to exit gracefully, or force-kill on timeout
      try {
        await exitPort.first.timeout(_disposeTimeout);
        workerExited = true;
      } on TimeoutException {
        isolate.kill(priority: Isolate.immediate);
        workerExited = false;
      } finally {
        exitPort.close();
      }
    }

    _isolate = null;
    _receivePort?.close();
    _receivePort = null;
    _errorPort?.close();
    _errorPort = null;
    _exitPort?.close();
    _exitPort = null;
    _sendPort = null;
    // Free the abort handle only if the worker exited cleanly. On the
    // force-kill path the worker may still be blocked in a native synthesis
    // call (Isolate.kill cannot interrupt in-flight native code) whose
    // callbacks read the flag, so freeing it here would be a use after free.
    // Leak the four bytes in that rare case.
    if (workerExited) _abortHandle?.free();
    _abortHandle = null;
    if (!_responseController.isClosed) {
      _responseController.close();
    }
  }

  static void _isolateEntryPoint(SendPort mainSendPort) {
    final receivePort = ReceivePort();
    mainSendPort.send(receivePort.sendPort);

    PiperTtsEngine? piperEngine;
    SpeechCppIrodoriEngine? irodoriEngine;
    TtsEngineType? activeEngineType;

    bool isEngineLoaded() {
      switch (activeEngineType) {
        case TtsEngineType.piper:
          return piperEngine?.isLoaded ?? false;
        case TtsEngineType.irodori:
          return irodoriEngine?.isLoaded ?? false;
        case null:
          return false;
      }
    }

    TtsSynthesisResult doSynthesize(SynthesizeMessage message) {
      switch (activeEngineType!) {
        case TtsEngineType.piper:
          return piperEngine!.synthesize(message.text);
        case TtsEngineType.irodori:
          return irodoriEngine!.synthesize(
            message.text,
            refWavPath: message.refWavPath,
            caption: message.caption,
          );
      }
    }

    void disposeEngines() {
      piperEngine?.dispose();
      piperEngine = null;
      irodoriEngine?.dispose();
      irodoriEngine = null;
      activeEngineType = null;
    }

    receivePort.listen((message) {
      if (message is LoadModelMessage) {
        try {
          disposeEngines();

          switch (message.engineType) {
            case TtsEngineType.piper:
              final next = PiperTtsEngine.open();
              next.loadModel(message.modelDir, dicDir: message.dicDir ?? '');
              if (message.lengthScale != null) {
                next.setLengthScale(message.lengthScale!);
              }
              if (message.noiseScale != null) {
                next.setNoiseScale(message.noiseScale!);
              }
              if (message.noiseW != null) {
                next.setNoiseW(message.noiseW!);
              }
              piperEngine = next;

            case TtsEngineType.irodori:
              final tempDir = message.referenceTempDir;
              final next = SpeechCppIrodoriEngine.open(
                convertMp3: tempDir == null
                    ? null
                    : Mp3ReferenceConverter(
                        tempDir: tempDir,
                        openDecoder: () =>
                            Mp3Decoder(LameDecoderBindings.open()),
                      ).toWav,
              );
              next.loadModel(
                message.modelDir,
                abortHandleAddress: message.abortHandleAddress,
              );
              irodoriEngine = next;
          }

          activeEngineType = message.engineType;
          mainSendPort.send(ModelLoadedResponse(success: true));
        } catch (e) {
          disposeEngines();
          mainSendPort.send(
            ModelLoadedResponse(success: false, error: e.toString()),
          );
        }
      } else if (message is SynthesizeMessage) {
        try {
          if (!isEngineLoaded()) {
            mainSendPort.send(
              SynthesisResultResponse(
                audio: null,
                sampleRate: 0,
                error: 'Model not loaded',
              ),
            );
            return;
          }

          irodoriEngine?.resetAbort();
          final result = doSynthesize(message);

          mainSendPort.send(
            SynthesisResultResponse(
              audio: copyAudioForTransfer(result.audio),
              sampleRate: result.sampleRate,
            ),
          );
        } catch (e) {
          mainSendPort.send(
            SynthesisResultResponse(
              audio: null,
              sampleRate: 0,
              error: e.toString(),
            ),
          );
        }
      } else if (message is DisposeMessage) {
        disposeEngines();
        receivePort.close();
      } else if (message is _CrashMessage) {
        // Intentionally thrown OUTSIDE any try/catch so it propagates as an
        // uncaught error, terminating the worker and firing the main isolate's
        // error/exit listeners (test-only; see debugCrashWorker).
        throw StateError('debugCrashWorker: intentional test crash');
      }
    });
  }
}
