import 'dart:ffi';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_isolate.dart';

/// Fake abort handle that records lifecycle calls, so the F111 handle behaviour
/// can be verified without the native library.
class _FakeAbortHandle implements TtsAbortHandle {
  _FakeAbortHandle(this.address);

  @override
  final int address;

  int abortCount = 0;
  int freeCount = 0;

  @override
  void abort() => abortCount++;

  @override
  void free() => freeCount++;
}

/// Creates [_FakeAbortHandle]s and records them.
class _FakeAbortHandleFactory {
  final List<_FakeAbortHandle> created = [];

  TtsAbortHandle create() {
    final handle = _FakeAbortHandle(0x1234 + created.length);
    created.add(handle);
    return handle;
  }
}

void main() {
  group('TtsIsolateMessage', () {
    test('LoadModelMessage holds the model directory', () {
      final msg = LoadModelMessage(
        modelDir: '/path/to/models',
        engineType: TtsEngineType.irodori,
      );
      expect(msg.modelDir, '/path/to/models');
    });

    test('LoadModelMessage holds piper engine type and params', () {
      final msg = LoadModelMessage(
        modelDir: '/path/to/model.onnx',
        engineType: TtsEngineType.piper,
        dicDir: '/path/to/dic',
        lengthScale: 0.8,
        noiseScale: 0.5,
        noiseW: 0.6,
      );
      expect(msg.engineType, TtsEngineType.piper);
      expect(msg.dicDir, '/path/to/dic');
      expect(msg.lengthScale, 0.8);
      expect(msg.noiseScale, 0.5);
      expect(msg.noiseW, 0.6);
    });

    test('LoadModelMessage holds irodori engine type', () {
      final msg = LoadModelMessage(
        modelDir: '/path/to/irodori',
        engineType: TtsEngineType.irodori,
      );
      expect(msg.engineType, TtsEngineType.irodori);
      expect(msg.modelDir, '/path/to/irodori');
    });

    test('SynthesizeMessage holds text', () {
      final msg = SynthesizeMessage(text: 'こんにちは');
      expect(msg.text, 'こんにちは');
      expect(msg.refWavPath, isNull);
    });

    test('SynthesizeMessage holds text and wav path', () {
      final msg = SynthesizeMessage(
        text: 'こんにちは',
        refWavPath: '/path/to/ref.wav',
      );
      expect(msg.text, 'こんにちは');
      expect(msg.refWavPath, '/path/to/ref.wav');
    });

    test('SynthesizeMessage defaults the caption to null', () {
      final msg = SynthesizeMessage(text: 'こんにちは');
      expect(msg.caption, isNull);
    });

    test('SynthesizeMessage holds the caption', () {
      final msg = SynthesizeMessage(
        text: 'こんにちは',
        refWavPath: '/path/to/ref.wav',
        caption: '落ち着いた大人の女性の声',
      );
      expect(msg.caption, '落ち着いた大人の女性の声');
    });

    test('DisposeMessage is a simple marker', () {
      final msg = DisposeMessage();
      expect(msg, isNotNull);
    });
  });

  group('TtsIsolateResponse', () {
    test('ModelLoadedResponse indicates success', () {
      final response = ModelLoadedResponse(success: true);
      expect(response.success, isTrue);
      expect(response.error, isNull);
    });

    test('ModelLoadedResponse indicates failure with error', () {
      final response = ModelLoadedResponse(
        success: false,
        error: 'model not found',
      );
      expect(response.success, isFalse);
      expect(response.error, 'model not found');
    });

    test('SynthesisResultResponse holds audio data', () {
      final audio = Float32List.fromList([0.1, 0.2, 0.3]);
      final response = SynthesisResultResponse(audio: audio, sampleRate: 24000);
      expect(response.audio!.length, 3);
      expect(response.sampleRate, 24000);
      expect(response.error, isNull);
    });

    test('SynthesisResultResponse holds error', () {
      final response = SynthesisResultResponse(
        audio: null,
        sampleRate: 0,
        error: 'synthesis failed',
      );
      expect(response.audio, isNull);
      expect(response.error, 'synthesis failed');
    });
  });

  group('TtsIsolate - graceful shutdown', () {
    test('dispose returns Future<void>', () {
      final ttsIsolate = TtsIsolate();
      // dispose() must return Future<void> (not void)
      final result = ttsIsolate.dispose();
      expect(result, isA<Future<void>>());
    });

    test('spawn and dispose completes gracefully', () async {
      final ttsIsolate = TtsIsolate();
      await ttsIsolate.spawn();
      // Should complete without error (isolate processes DisposeMessage and exits)
      await ttsIsolate.dispose();
    });

    test('dispose without spawn completes safely', () async {
      final ttsIsolate = TtsIsolate();
      await ttsIsolate.dispose();
    });

    test('double dispose is safe', () async {
      final ttsIsolate = TtsIsolate();
      await ttsIsolate.spawn();
      await ttsIsolate.dispose();
      await ttsIsolate.dispose();
    });

    test('dispose completes within timeout', () async {
      final ttsIsolate = TtsIsolate();
      await ttsIsolate.spawn();

      // Dispose should complete well within the 2 second timeout
      await ttsIsolate.dispose().timeout(const Duration(seconds: 3));
    });
  });

  group('copyAudioForTransfer', () {
    test('copies only the audio a view covers, not its whole buffer', () {
      final buffer = Float32List.fromList([9, 1, 2, 3, 9, 9, 9, 9]);
      final view = buffer.buffer.asFloat32List(4, 3);

      final copy = copyAudioForTransfer(view);

      expect(copy, Float32List.fromList([1, 2, 3]));
      expect(copy.buffer.lengthInBytes, 3 * 4);
    });

    test('copies a list that owns its buffer as it is', () {
      final audio = Float32List.fromList([0.5, -0.5]);

      expect(copyAudioForTransfer(audio), audio);
    });
  });

  group('TtsAbortFlag', () {
    test('owns a flag that starts clear and that abort sets', () {
      final handle = TtsAbortFlag.allocate();
      addTearDown(handle.free);
      final flag = Pointer<Int32>.fromAddress(handle.address);

      expect(handle.address, isNot(0));
      expect(flag.value, 0);

      handle.abort();

      expect(flag.value, 1);
    });
  });

  group('TtsIsolate - the abort handle', () {
    test('needs no engine library, and abort sets it', () async {
      final iso = TtsIsolate();
      await iso.spawn();
      final flag = Pointer<Int32>.fromAddress(iso.debugAbortHandleAddress!);

      iso.abort();

      expect(flag.value, 1);
      await iso.dispose();
    });

    test('one handle is created at spawn, before any load', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);

      await iso.spawn();

      expect(iso.debugAbortHandleAddress, factory.created.single.address);

      await iso.dispose();
    });

    test('stays the same across model reloads and engine switches', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);
      await iso.spawn();
      final before = iso.debugAbortHandleAddress;

      // The worker fails to load these, which does not matter here: the abort
      // target must not depend on what is loaded.
      final replies = iso.responses.take(3).toList();
      iso.loadModel('/nonexistent/a', engineType: TtsEngineType.piper);
      iso.loadModel('/nonexistent/b', engineType: TtsEngineType.irodori);
      iso.loadModel('/nonexistent/c', engineType: TtsEngineType.piper);
      await replies;

      expect(before, isNotNull);
      expect(iso.debugAbortHandleAddress, before);
      expect(factory.created, hasLength(1));

      iso.abort();
      expect(factory.created.single.abortCount, 1);

      await iso.dispose();
    });

    test('abort before any load is safe', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);
      await iso.spawn();

      iso.abort();

      expect(factory.created.single.abortCount, 1);
      await iso.dispose();
    });

    test('dispose frees it once the worker has ended', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);
      await iso.spawn();
      expect(factory.created.single.freeCount, 0);

      await iso.dispose();

      expect(factory.created.single.freeCount, 1);
    });

    test('dispose without spawn creates and frees none', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);

      await iso.dispose();

      expect(factory.created, isEmpty);
    });
  });

  group('TtsIsolate - worker death detection (F144)', () {
    test('worker uncaught error emits a WorkerDiedResponse', () async {
      final iso = TtsIsolate();
      await iso.spawn();

      final deaths = <WorkerDiedResponse>[];
      final sub = iso.responses.listen((r) {
        if (r is WorkerDiedResponse) deaths.add(r);
      });

      iso.debugCrashWorker();
      await Future<void>.delayed(const Duration(milliseconds: 300));

      expect(
        deaths,
        hasLength(1),
        reason: 'an abnormally terminated worker must surface a death signal',
      );

      await sub.cancel();
      await iso.dispose();
    });

    test(
      'error and exit listeners coalesce to a single WorkerDiedResponse',
      () async {
        final iso = TtsIsolate();
        await iso.spawn();

        final deaths = <WorkerDiedResponse>[];
        final sub = iso.responses.listen((r) {
          if (r is WorkerDiedResponse) deaths.add(r);
        });

        // A fatal uncaught error fires BOTH addErrorListener and
        // addOnExitListener; the death signal must still be emitted only once.
        iso.debugCrashWorker();
        await Future<void>.delayed(const Duration(milliseconds: 400));

        expect(deaths, hasLength(1));

        await sub.cancel();
        await iso.dispose();
      },
    );

    test('normal dispose does not emit WorkerDiedResponse', () async {
      final iso = TtsIsolate();
      await iso.spawn();

      final deaths = <WorkerDiedResponse>[];
      final sub = iso.responses.listen((r) {
        if (r is WorkerDiedResponse) deaths.add(r);
      });

      await iso.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(
        deaths,
        isEmpty,
        reason: 'graceful dispose is not an abnormal worker death',
      );

      await sub.cancel();
    });

    test('worker death path still frees the abort handle on dispose', () async {
      final factory = _FakeAbortHandleFactory();
      final iso = TtsIsolate(abortHandleFactory: factory.create);
      await iso.spawn();

      iso.debugCrashWorker();
      await Future<void>.delayed(const Duration(milliseconds: 300));

      await iso.dispose();

      for (final handle in factory.created) {
        expect(
          handle.freeCount,
          1,
          reason:
              'a Dart-level worker death leaves no native call in flight, '
              'so the handle is safe to free',
        );
      }
    });
  });
}
