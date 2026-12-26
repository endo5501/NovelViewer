import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show AppLifecycleState, TextRange;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/synthesis_foreground_gate.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_database.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_language.dart';
import 'package:novel_viewer/features/tts/data/tts_isolate.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/tts_streaming_controller.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _LoadModelCall {
  _LoadModelCall({
    required this.modelDir,
    required this.engineType,
    required this.languageId,
    this.dicDir,
    this.lengthScale,
    this.noiseScale,
    this.noiseW,
    this.embeddingCacheDir,
  });
  final String modelDir;
  final TtsEngineType engineType;
  final int languageId;
  final String? dicDir;
  final double? lengthScale;
  final double? noiseScale;
  final double? noiseW;
  final String? embeddingCacheDir;
}

/// Fake TtsIsolate that auto-responds to synthesis requests.
class _FakeTtsIsolate implements TtsIsolate {
  final _responseController = StreamController<TtsIsolateResponse>.broadcast();
  bool spawned = false;
  bool disposed = false;
  bool aborted = false;
  final synthesizeRequests = <String>[];
  final synthesizeRefWavPaths = <String?>[];
  final synthesizeCaptions = <String?>[];
  final loadModelCalls = <_LoadModelCall>[];

  /// When true, `loadModel` responds with `ModelLoadedResponse(success: false)`
  /// to simulate a native model-load failure.
  bool failModelLoad = false;

  /// When true, `loadModel` never responds, as a load still in progress.
  bool blockModelLoad = false;

  /// Runs when `loadModel` or `synthesize` is called, before any response:
  /// lets a test send the app to the background while the work is running.
  void Function()? onLoadModel;
  void Function()? onSynthesize;

  /// 1-based index of the synthesize call that should respond with an engine
  /// error (null audio + error string). null means every call succeeds.
  int? failSynthesisOnCall;
  String synthesisErrorMessage = 'synthesis failed';

  /// When true, synthesis responses are queued in [heldSyntheses] instead of
  /// being sent, until [releaseSynthesis] sends them — a synthesis that is
  /// still running.
  bool holdSynthesis = false;
  final heldSyntheses = <void Function()>[];

  void releaseSynthesis() {
    final pending = List.of(heldSyntheses);
    heldSyntheses.clear();
    for (final send in pending) {
      send();
    }
  }

  @override
  Stream<TtsIsolateResponse> get responses => _responseController.stream;

  @override
  int? debugAbortHandleAddressFor(TtsAbortFamily family) => null;

  @override
  Future<void> spawn() async {
    spawned = true;
  }

  @override
  void loadModel(
    String modelDir, {
    TtsEngineType engineType = TtsEngineType.qwen3,
    int nThreads = 4,
    int languageId = TtsLanguage.defaultLanguageId,
    String? dicDir,
    double? lengthScale,
    double? noiseScale,
    double? noiseW,
    String? embeddingCacheDir,
    bool durationCorrection = false,
    IrodoriRuntime irodoriRuntime = IrodoriRuntime.audioCpp,
    String? referenceTempDir,
    bool irodoriAcceptsGuidance = false,
    String? irodoriCodecDecoder,
  }) {
    loadModelCalls.add(
      _LoadModelCall(
        modelDir: modelDir,
        engineType: engineType,
        languageId: languageId,
        dicDir: dicDir,
        lengthScale: lengthScale,
        noiseScale: noiseScale,
        noiseW: noiseW,
        embeddingCacheDir: embeddingCacheDir,
      ),
    );
    onLoadModel?.call();
    if (blockModelLoad) return;
    Future.microtask(() {
      if (_responseController.isClosed) return;
      _responseController.add(
        ModelLoadedResponse(
          success: !failModelLoad,
          error: failModelLoad ? 'model load failed' : null,
        ),
      );
    });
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
    synthesizeRequests.add(text);
    synthesizeRefWavPaths.add(refWavPath);
    synthesizeCaptions.add(caption);
    final callNumber = synthesizeRequests.length;
    onSynthesize?.call();
    void respond() {
      if (_responseController.isClosed) return;
      if (failSynthesisOnCall != null && callNumber == failSynthesisOnCall) {
        _responseController.add(
          SynthesisResultResponse(
            audio: null,
            sampleRate: 24000,
            error: synthesisErrorMessage,
          ),
        );
      } else {
        _responseController.add(
          SynthesisResultResponse(
            audio: Float32List.fromList([0.1, 0.2, 0.3]),
            sampleRate: 24000,
          ),
        );
      }
    }

    if (holdSynthesis) {
      heldSyntheses.add(respond);
    } else {
      Future.microtask(respond);
    }
  }

  @override
  Future<void> dispose() async {
    disposed = true;
    if (!_responseController.isClosed) {
      _responseController.close();
    }
  }

  @override
  void abort() {
    aborted = true;
  }

  @override
  void debugCrashWorker() {}

  @override
  bool get hasWorkerDied => false;
}

/// Fake audio player that auto-completes playback after a microtask delay.
class _AutoCompleteAudioPlayer implements TtsAudioPlayer {
  final _stateController = StreamController<TtsPlayerState>.broadcast();
  String? currentFilePath;
  bool isPlaying = false;
  bool isDisposed = false;
  final playedFiles = <String>[];

  @override
  Stream<TtsPlayerState> get playerStateStream => _stateController.stream;

  @override
  Future<void> setFilePath(String path) async {
    currentFilePath = path;
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    playedFiles.add(currentFilePath!);
    _stateController.add(TtsPlayerState.playing);
    // Auto-complete after a short delay
    Future.delayed(const Duration(milliseconds: 10), () {
      if (isPlaying && !isDisposed) {
        isPlaying = false;
        _stateController.add(TtsPlayerState.completed);
      }
    });
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _stateController.add(TtsPlayerState.paused);
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    _stateController.add(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    if (!_stateController.isClosed) {
      _stateController.close();
    }
  }
}

/// Fake audio player with manual completion control.
class _ManualAudioPlayer implements TtsAudioPlayer {
  final _stateController = StreamController<TtsPlayerState>.broadcast();
  String? currentFilePath;
  bool isPlaying = false;
  bool isDisposed = false;
  final playedFiles = <String>[];
  int pauseCount = 0;

  @override
  Stream<TtsPlayerState> get playerStateStream => _stateController.stream;

  @override
  Future<void> setFilePath(String path) async {
    currentFilePath = path;
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    playedFiles.add(currentFilePath!);
    _stateController.add(TtsPlayerState.playing);
  }

  @override
  Future<void> pause() async {
    pauseCount++;
    isPlaying = false;
    _stateController.add(TtsPlayerState.paused);
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    _stateController.add(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    if (!_stateController.isClosed) {
      _stateController.close();
    }
  }

  void simulateCompletion() {
    isPlaying = false;
    _stateController.add(TtsPlayerState.completed);
  }

  /// The system pausing the player on its own: a phone call, unplugged
  /// headphones. just_audio reports the loaded segment as not playing.
  void simulateSystemPause() {
    isPlaying = false;
    _stateController.add(TtsPlayerState.paused);
  }

  /// The system resuming the player after an interruption it paused for.
  void simulateSystemResume() {
    isPlaying = true;
    _stateController.add(TtsPlayerState.playing);
  }
}

/// A player whose `setFilePath` waits for the test, as a file still loading.
class _SlowLoadingAudioPlayer extends _ManualAudioPlayer {
  Completer<void>? loading;

  @override
  Future<void> setFilePath(String path) async {
    final gate = loading = Completer<void>();
    await gate.future;
    await super.setFilePath(path);
  }
}

/// A player whose `play()` future completes only when playback pauses, stops
/// or ends, as just_audio's does.
class _BlockingPlayAudioPlayer extends _ManualAudioPlayer {
  Completer<void>? _playing;

  @override
  Future<void> play() async {
    await super.play();
    final playing = _playing = Completer<void>();
    await playing.future;
  }

  void _release() {
    final playing = _playing;
    _playing = null;
    if (playing != null && !playing.isCompleted) playing.complete();
  }

  @override
  Future<void> pause() async {
    _release();
    await super.pause();
  }

  @override
  void simulateCompletion() {
    _release();
    super.simulateCompletion();
  }

  @override
  Future<void> stop() async {
    _release();
    await super.stop();
  }
}

/// A player whose next `play()` cannot activate the audio session, as in a
/// call: just_audio reports playing and then reverts it.
class _ActivationFailingAudioPlayer extends _ManualAudioPlayer {
  bool failNextPlay = false;

  @override
  Future<void> play() async {
    await super.play();
    if (failNextPlay) {
      failNextPlay = false;
      simulateSystemPause();
    }
  }
}

/// Fake audio player that throws on dispose to simulate cleanup failures.
class _ThrowingDisposeAudioPlayer extends _ManualAudioPlayer {
  @override
  Future<void> dispose() async {
    throw Exception('dispose failed: DB closed');
  }
}

/// Fake audio player that simulates just_audio's BehaviorSubject behavior:
/// new subscribers to playerStateStream immediately receive the latest state.
/// This is critical for catching bugs where a stale 'completed' state from
/// a previous segment causes the next segment to be skipped.
class _BehaviorSubjectAudioPlayer implements TtsAudioPlayer {
  TtsPlayerState _lastState = TtsPlayerState.stopped;
  final _emitCallbacks = <void Function(TtsPlayerState)>[];
  String? currentFilePath;
  bool isPlaying = false;
  bool isDisposed = false;
  final playedFiles = <String>[];

  void _emit(TtsPlayerState state) {
    _lastState = state;
    for (final cb in List.of(_emitCallbacks)) {
      cb(state);
    }
  }

  @override
  Stream<TtsPlayerState> get playerStateStream {
    // Use sync controller to simulate BehaviorSubject's synchronous replay
    final controller = StreamController<TtsPlayerState>(sync: true);
    controller.add(_lastState); // Delivered synchronously on listen
    void cb(TtsPlayerState state) {
      if (!controller.isClosed) controller.add(state);
    }

    _emitCallbacks.add(cb);
    controller.onCancel = () {
      _emitCallbacks.remove(cb);
      controller.close();
    };
    return controller.stream;
  }

  @override
  Future<void> setFilePath(String path) async {
    currentFilePath = path;
    // Simulate just_audio: setFilePath resets processingState to ready
    // but playing stays the same. Adapter maps ready+playing to 'playing'.
    if (_lastState == TtsPlayerState.completed) {
      _emit(TtsPlayerState.playing);
    }
  }

  @override
  Future<void> play() async {
    // Simulate just_audio: play() is a no-op when playing is already true.
    // In just_audio 0.9.46, line 939: if (playing) return;
    if (isPlaying) return;
    isPlaying = true;
    playedFiles.add(currentFilePath!);
    _emit(TtsPlayerState.playing);
    Future.delayed(const Duration(milliseconds: 10), () {
      if (isPlaying && !isDisposed) {
        // Note: in just_audio, playing stays true after completion.
        // stop() must be called to reset playing to false.
        _emit(TtsPlayerState.completed);
      }
    });
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _emit(TtsPlayerState.paused);
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    _emit(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    _emitCallbacks.clear();
  }
}

Uint8List _makeWavBytes() {
  return WavWriter.toBytes(
    audio: Float32List.fromList([0.1, 0.2, 0.3, 0.4, 0.5]),
    sampleRate: 24000,
  );
}

String _computeTextHash(String text) => computeContentHash(text);

/// A foreground gate the test moves between front and background.
class _FakeForegroundGate implements SynthesisForegroundGate {
  @override
  bool isForeground = true;

  @override
  int backgroundCount = 0;

  void goBackground() {
    isForeground = false;
    backgroundCount++;
  }

  void goForeground() => isForeground = true;

  @override
  Future<void> whenForeground() => throw UnimplementedError();
}

/// Test helper that builds a Qwen3 engine config with sensible defaults.
Qwen3EngineConfig _qwen3Config({
  String modelDir = '/fake/model',
  int sampleRate = 24000,
  int languageId = TtsLanguage.defaultLanguageId,
  String? refWavPath,
  String? embeddingCacheDir,
}) => Qwen3EngineConfig(
  modelDir: modelDir,
  sampleRate: sampleRate,
  languageId: languageId,
  refWavPath: refWavPath,
  embeddingCacheDir: embeddingCacheDir,
);

/// Test helper that builds an Irodori engine config with sensible defaults.
IrodoriEngineConfig _irodoriConfig({
  String modelDir = '/fake/irodori',
  int sampleRate = 48000,
  String? refWavPath,
  double speakerGuidanceScale = 5.0,
  double captionGuidanceScale = 3.0,
  int numInferenceSteps = 40,
  IrodoriModelVariant variant = IrodoriModelVariant.v3,
}) => IrodoriEngineConfig(
  modelDir: modelDir,
  sampleRate: sampleRate,
  variant: variant,
  refWavPath: refWavPath,
  speakerGuidanceScale: speakerGuidanceScale,
  captionGuidanceScale: captionGuidanceScale,
  numInferenceSteps: numInferenceSteps,
);

/// Test helper that builds a Piper engine config with sensible defaults.
PiperEngineConfig _piperConfig({
  String modelDir = '/fake/piper/model.onnx',
  int sampleRate = 22050,
  String dicDir = '/fake/dic',
  double lengthScale = 1.0,
  double noiseScale = 0.667,
  double noiseW = 0.8,
}) => PiperEngineConfig(
  modelDir: modelDir,
  sampleRate: sampleRate,
  dicDir: dicDir,
  lengthScale: lengthScale,
  noiseScale: noiseScale,
  noiseW: noiseW,
);

void main() {
  late Directory tempDir;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;
  late TtsDictionaryDatabase dictDatabase;
  late TtsDictionaryRepository dictRepository;
  late ProviderContainer container;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('tts_streaming_test_');
    database = TtsAudioDatabase(tempDir.path);
    repository = TtsAudioRepository(database);
    dictDatabase = TtsDictionaryDatabase(tempDir.path);
    dictRepository = TtsDictionaryRepository(dictDatabase);
    container = ProviderContainer();
  });

  tearDown(() async {
    container.dispose();
    await database.close();
    await dictDatabase.close();
    tempDir.deleteSync(recursive: true);
  });

  group('TtsStreamingController', () {
    group('reader injection (F046)', () {
      test(
        'operates with a custom Reader without a ProviderContainer',
        () async {
          // Build a Reader that delegates to a private container the test owns
          // directly, with no ProviderScope or context anywhere in scope.
          final readerContainer = ProviderContainer();
          addTearDown(readerContainer.dispose);

          final isolate = _FakeTtsIsolate();
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: readerContainer.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: 'こんにちは。',
            fileName: 'reader_inject.txt',
            config: _qwen3Config(),
          );

          // The injected reader's container is what the controller mutates,
          // proving that no implicit ProviderScope/containerOf was used.
          expect(
            readerContainer.read(ttsPlaybackStateProvider),
            TtsPlaybackState.stopped,
          );
          expect(readerContainer.read(ttsHighlightRangeProvider), isNull);
          expect(isolate.synthesizeRequests, isNotEmpty);
        },
      );
    });

    // v5 reads [...] and <...> as tags, so the novel's own brackets are taken
    // out before the dictionary (design D6).
    group('text tag brackets', () {
      Future<_FakeTtsIsolate> play(TtsEngineConfig config) async {
        final isolate = _FakeTtsIsolate();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: _AutoCompleteAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );
        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '[注]今日は<b>晴れ</b>。',
          fileName: 'ep01.txt',
          config: config,
        );
        return isolate;
      }

      test('an unsaved segment is spoken without them on v5', () async {
        final isolate = await play(
          _irodoriConfig(variant: IrodoriModelVariant.v5),
        );

        expect(isolate.synthesizeRequests.first, '注今日はb晴れ/b。');
      });

      test(
        'an unsaved segment is spoken without them on v5 PDD 4step',
        () async {
          final isolate = await play(
            _irodoriConfig(variant: IrodoriModelVariant.v5Pdd4),
          );

          expect(isolate.synthesizeRequests.first, '注今日はb晴れ/b。');
        },
      );

      test('an unsaved segment keeps them on another variant', () async {
        final isolate = await play(_irodoriConfig());

        expect(isolate.synthesizeRequests.first, '[注]今日は<b>晴れ</b>。');
      });
    });

    group('dictionary integration', () {
      test(
        'converts segment text using dictionary before storing and synthesizing',
        () async {
          await dictRepository.addEntry('エルリック', 'えるりっく');

          final isolate = _FakeTtsIsolate();
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
            dictionaryRepository: dictRepository,
          );

          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: 'エルリックは勇者だ。',
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          expect(isolate.synthesizeRequests.first, contains('えるりっく'));
          expect(isolate.synthesizeRequests.first, isNot(contains('エルリック')));

          final episode = await repository.findEpisodeByFileName('ep01.txt');
          final segments = await repository.getSegments(episode!.id);
          expect(segments.any((s) => s.text.contains('えるりっく')), isTrue);
        },
      );

      test('does not convert when dictionaryRepository is null', () async {
        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: 'エルリックは勇者だ。',
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        expect(isolate.synthesizeRequests.first, contains('エルリック'));
      });

      test(
        'existing DB segment text is used as-is without re-applying dictionary',
        () async {
          await dictRepository.addEntry('エルリック', 'えるりっく');

          // First run: creates segments with converted text in DB
          final isolate1 = _FakeTtsIsolate();
          final player1 = _AutoCompleteAudioPlayer();
          final controller1 = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate1,
            audioPlayer: player1,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
            dictionaryRepository: dictRepository,
          );
          await controller1.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: 'エルリックは勇者だ。',
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          // Second run: same text hash, replays from DB, no new synthesis
          final isolate2 = _FakeTtsIsolate();
          final player2 = _AutoCompleteAudioPlayer();
          final controller2 = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate2,
            audioPlayer: player2,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
            dictionaryRepository: dictRepository,
          );
          await controller2.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: 'エルリックは勇者だ。',
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          // Second run reuses stored audio - no synthesis calls
          expect(isolate2.synthesizeRequests, isEmpty);
        },
      );
    });

    test('fresh start: generates and plays all segments', () async {
      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // All segments should have been synthesized
      expect(isolate.synthesizeRequests, hasLength(2));

      // Episode should be completed
      final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
      expect(episode, isNotNull);
      expect(episode!.status, TtsEpisodeStatus.completed);

      // Text hash should be stored
      expect(episode.textHash, isNotNull);
      expect(episode.textHash, _computeTextHash('文1。文2。'));

      // Segments should exist in DB
      final segments = await repository.getSegments(episode.id);
      expect(segments, hasLength(2));
    });

    test('play completed episode without generation', () async {
      // Pre-create completed episode with segments
      const text = '文1。文2。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.completed,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '文1。',
        textOffset: 0,
        textLength: 3,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 1,
        text: '文2。',
        textOffset: 3,
        textLength: 3,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // Should NOT have synthesized anything
      expect(isolate.synthesizeRequests, isEmpty);
      expect(isolate.spawned, isFalse);

      // Both segments should have been played
      expect(player.playedFiles, hasLength(2));
    });

    test(
      'resume from partial episode: plays stored then generates remaining',
      () async {
        const text = '文1。文2。文3。';
        final episodeId = await repository.createEpisode(
          fileName: '0001_テスト.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
          textHash: _computeTextHash(text),
        );
        // Only segment 0 is stored
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文1。',
          textOffset: 0,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        // Should have synthesized only segments 1 and 2 (skipped 0)
        expect(isolate.synthesizeRequests, hasLength(2));
        expect(isolate.synthesizeRequests[0], '文2。');
        expect(isolate.synthesizeRequests[1], '文3。');

        // All 3 segments should have been played
        expect(player.playedFiles, hasLength(3));

        // Episode should be completed
        final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
      },
    );

    test('text hash mismatch deletes existing data and starts fresh', () async {
      const oldText = '古いテキスト。';
      const newText = '新しいテキスト。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.completed,
        textHash: _computeTextHash(oldText),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '古いテキスト。',
        textOffset: 0,
        textLength: 7,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: newText,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // Should have generated new text
      expect(isolate.synthesizeRequests, hasLength(1));
      expect(isolate.synthesizeRequests[0], '新しいテキスト。');

      // Episode should have new text hash
      final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
      expect(episode!.textHash, _computeTextHash(newText));
    });

    test('stop during streaming preserves data with partial status', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      // Start generation+playback in the background
      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。文3。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // Wait for first segment to start playing
      await _pumpUntil(() => player.isPlaying);

      // Stop while playing
      await controller.stop();
      await future;

      // Episode should be partial (since not all segments completed playback)
      final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
      expect(episode, isNotNull);
      final status = episode!.status;
      expect(
        status == TtsEpisodeStatus.partial ||
            status == TtsEpisodeStatus.completed,
        isTrue,
      );

      // Abort should have been called before dispose
      expect(isolate.aborted, isTrue);

      // Playback state should be stopped
      expect(
        container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.stopped,
      );
      expect(container.read(ttsHighlightRangeProvider), isNull);
    });

    test('pause and resume during streaming', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      await _pumpUntil(() => player.isPlaying);

      // Pause
      await controller.pause();
      expect(container.read(ttsPlaybackStateProvider), TtsPlaybackState.paused);

      // Resume
      await controller.resume();
      expect(
        container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.playing,
      );

      // Complete all segments to finish
      player.simulateCompletion();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();
      await future;
    });

    test('highlight is set during playback', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      await _pumpUntil(() => player.isPlaying);

      // Highlight should be set for first segment
      final highlight = container.read(ttsHighlightRangeProvider);
      expect(highlight, isNotNull);
      expect(highlight!.start, 0);

      // Stop to finish the test cleanly
      await controller.stop();
      await future;
    });

    test(
      'plays all segments without skipping with BehaviorSubject stream',
      () async {
        // This test verifies the fix for a bug where just_audio's
        // BehaviorSubject-backed playerStateStream replays the 'completed' state
        // from the previous segment, causing every other segment to be skipped.
        final isolate = _FakeTtsIsolate();
        final player = _BehaviorSubjectAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。文3。文4。',
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        // All 4 segments must be played - no skipping
        expect(player.playedFiles, hasLength(4));

        final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
      },
    );

    test('stop clears highlight and sets stopped state', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      await _pumpUntil(() => player.isPlaying);
      await controller.stop();
      await future;

      expect(
        container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.stopped,
      );
      expect(container.read(ttsHighlightRangeProvider), isNull);
    });

    test(
      'stop clears all state even when audioPlayer.dispose throws',
      () async {
        final isolate = _FakeTtsIsolate();
        final player = _ThrowingDisposeAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final future = controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。',
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        await _pumpUntil(() => player.isPlaying);

        // Verify highlight is set before stop
        expect(container.read(ttsHighlightRangeProvider), isNotNull);

        // stop() should not throw even when dispose fails
        await controller.stop();
        await future;

        // All state must be cleared despite the exception
        expect(
          container.read(ttsPlaybackStateProvider),
          TtsPlaybackState.stopped,
        );
        expect(container.read(ttsHighlightRangeProvider), isNull);
        expect(container.read(ttsGenerationProgressProvider).current, 0);
        expect(container.read(ttsGenerationProgressProvider).total, 0);
      },
    );

    test(
      'plays mixed generation state: some segments have audio, some do not',
      () async {
        // Simulate edit screen scenario: segment 0 and 2 have audio, 1 does not
        const text = '文1。文2。文3。';
        final episodeId = await repository.createEpisode(
          fileName: '0001_テスト.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
          textHash: _computeTextHash(text),
        );
        // Segment 0: has audio
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文1。',
          textOffset: 0,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
        // Segment 1: edited text, no audio (from edit screen)
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '編集済み文2。',
          textOffset: 3,
          textLength: 3,
        );
        // Segment 2: has audio
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 2,
          text: '文3。',
          textOffset: 6,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        // Should have synthesized only segment 1 (the one without audio)
        expect(isolate.synthesizeRequests, hasLength(1));
        expect(isolate.synthesizeRequests[0], '編集済み文2。');

        // All 3 segments should have been played
        expect(player.playedFiles, hasLength(3));

        // Episode should be completed
        final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
      },
    );

    test('on-demand generation uses DB text for edited segments', () async {
      const text = '山奥の一軒家。散歩に出かけよう。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      // Segment 0: edited text, no audio
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '山奥のいっけんや。',
        textOffset: 0,
        textLength: 6,
      );
      // Segment 1: no DB record at all

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // Both segments should be synthesized
      expect(isolate.synthesizeRequests, hasLength(2));
      // Segment 0: should use the edited text from DB
      expect(isolate.synthesizeRequests[0], '山奥のいっけんや。');
      // Segment 1: should use original text from TextSegmenter
      expect(isolate.synthesizeRequests[1], '散歩に出かけよう。');

      // Both should have been played
      expect(player.playedFiles, hasLength(2));
    });

    test('irodori: stored segment memo is passed as caption', () async {
      const text = '一文目。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 48000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '一文目。',
        textOffset: 0,
        textLength: 4,
      );
      await repository.updateSegmentMemo(episodeId, 0, '怒って叫んでいる');

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _irodoriConfig(modelDir: '/models'),
      );

      expect(isolate.synthesizeRequests, hasLength(1));
      expect(isolate.synthesizeCaptions.single, '怒って叫んでいる');
    });

    test('irodori: empty stored memo yields no caption', () async {
      const text = '一文目。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 48000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '一文目。',
        textOffset: 0,
        textLength: 4,
      );
      await repository.updateSegmentMemo(episodeId, 0, '');

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _irodoriConfig(modelDir: '/models'),
      );

      expect(isolate.synthesizeRequests, hasLength(1));
      expect(isolate.synthesizeCaptions.single, isNull);
    });

    test(
      'irodori: fresh segments without a memo synthesize caption-less',
      () async {
        const text = '一文目。';

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _irodoriConfig(modelDir: '/models'),
        );

        expect(isolate.synthesizeRequests, hasLength(1));
        expect(isolate.synthesizeCaptions.single, isNull);
      },
    );

    test('qwen3: stored segment memo is NOT passed as caption', () async {
      const text = '一文目。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '一文目。',
        textOffset: 0,
        textLength: 4,
      );
      await repository.updateSegmentMemo(episodeId, 0, '怒って叫んでいる');

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      expect(isolate.synthesizeRequests, hasLength(1));
      expect(isolate.synthesizeCaptions.single, isNull);
    });

    test('on-demand generation uses per-segment ref_wav_path', () async {
      const text = '文1。文2。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      // Segment 0: no audio, has per-segment ref_wav_path
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '文1。',
        textOffset: 0,
        textLength: 3,
        refWavPath: '/voices/custom_voice.wav',
      );
      // Segment 1: no DB record, should use global ref_wav_path

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(
          modelDir: '/models',
          refWavPath: '/voices/global_voice.wav',
        ),
      );

      // Both should be synthesized
      expect(isolate.synthesizeRequests, hasLength(2));
      // Segment 0: should use per-segment ref_wav_path
      expect(isolate.synthesizeRefWavPaths[0], '/voices/custom_voice.wav');
      // Segment 1: should use global ref_wav_path
      expect(isolate.synthesizeRefWavPaths[1], '/voices/global_voice.wav');
      // Verify playback happened
      expect(player.playedFiles, hasLength(2));
    });

    test('on-demand generation resolves ref_wav_path via callback', () async {
      const text = '文1。文2。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      // Segment 0: no audio, has per-segment ref_wav_path (filename only)
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '文1。',
        textOffset: 0,
        textLength: 3,
        refWavPath: 'custom_voice.wav',
      );

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(
          modelDir: '/models',
          refWavPath: '/full/path/to/voices/global_voice.wav',
        ),
        resolveRefWavPath: (fileName) => '/full/path/to/voices/$fileName',
      );

      expect(isolate.synthesizeRequests, hasLength(2));
      // Segment 0: filename resolved to full path via callback
      expect(
        isolate.synthesizeRefWavPaths[0],
        '/full/path/to/voices/custom_voice.wav',
      );
      // Segment 1: no DB record, uses global ref_wav_path
      expect(
        isolate.synthesizeRefWavPaths[1],
        '/full/path/to/voices/global_voice.wav',
      );
    });

    test('a segment\'s reference the engine cannot read is spoken without '
        'one', () async {
      const text = '文1。文2。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 48000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '文1。',
        textOffset: 0,
        textLength: 3,
        refWavPath: 'narrator.flac',
      );

      final isolate = _FakeTtsIsolate();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: _AutoCompleteAudioPlayer(),
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _irodoriConfig(
          variant: IrodoriModelVariant.v41Mf,
          refWavPath: '/voices/global.wav',
        ),
        resolveRefWavPath: (fileName) => '/voices/$fileName',
      );

      expect(isolate.synthesizeRefWavPaths, [null, '/voices/global.wav']);
    });

    test(
      'a segment\'s MP3 reference is used on the speech.cpp variant',
      () async {
        const text = '文1。文2。';
        final episodeId = await repository.createEpisode(
          fileName: '0001_テスト.txt',
          sampleRate: 48000,
          status: TtsEpisodeStatus.partial,
          textHash: _computeTextHash(text),
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文1。',
          textOffset: 0,
          textLength: 3,
          refWavPath: 'narrator.mp3',
        );

        final isolate = _FakeTtsIsolate();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: _AutoCompleteAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _irodoriConfig(
            variant: IrodoriModelVariant.v41Mf,
            refWavPath: '/voices/global.wav',
          ),
          resolveRefWavPath: (fileName) => '/voices/$fileName',
        );

        expect(isolate.synthesizeRefWavPaths, [
          '/voices/narrator.mp3',
          '/voices/global.wav',
        ]);
      },
    );

    test(
      'on-demand generation stores NULL ref_wav_path for new segments',
      () async {
        const text = '文1。文2。';

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/full/path/to/voices/global_voice.wav',
          ),
        );

        // Check that inserted segments have ref_wav_path = NULL
        final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
        final segments = await repository.getSegments(episode!.id);
        expect(segments, hasLength(2));
        for (final segment in segments) {
          expect(
            segment.refWavPath,
            isNull,
            reason:
                'New segments should store NULL ref_wav_path, '
                'not the global full path',
          );
        }
      },
    );

    test('start from text offset plays from the matching segment', () async {
      const text = '文1。文2。文3。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.completed,
        textHash: _computeTextHash(text),
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 0,
        text: '文1。',
        textOffset: 0,
        textLength: 3,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 1,
        text: '文2。',
        textOffset: 3,
        textLength: 3,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );
      await repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: 2,
        text: '文3。',
        textOffset: 6,
        textLength: 3,
        audioData: _makeWavBytes(),
        sampleCount: 5,
      );

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
        startOffset: 4, // Should match segment 1 (text_offset=3)
      );

      // Should play segments 1 and 2 (skipping segment 0)
      expect(player.playedFiles, hasLength(2));
      // No generation needed
      expect(isolate.synthesizeRequests, isEmpty);
    });

    test('start from text offset works with no stored segments', () async {
      // Regression: the start segment used to be resolved by querying
      // tts_segments, which only holds generated/edited rows. With an empty
      // table every offset fell back to segment 0.
      const text = '文1。文2。文3。文4。文5。';
      // Segment offsets: 0, 3, 6, 9, 12.

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
        startOffset: 7, // inside segment 2 (offset 6)
      );

      // Segments 2, 3, 4 only.
      expect(isolate.synthesizeRequests, ['文3。', '文4。', '文5。']);
      expect(player.playedFiles, hasLength(3));
    });

    test('start from a text offset beyond the stored segments', () async {
      // The stored rows cover offsets 0-5 only; selecting further in must not
      // collapse onto the last stored segment.
      const text = '文1。文2。文3。文4。文5。';
      final episodeId = await repository.createEpisode(
        fileName: '0001_テスト.txt',
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      for (var i = 0; i < 2; i++) {
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: i,
          text: '文${i + 1}。',
          textOffset: i * 3,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
      }

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
        startOffset: 13, // inside segment 4 (offset 12)
      );

      expect(isolate.synthesizeRequests, [
        '文5。',
      ], reason: 'must start at segment 4, not at the last stored segment 1');
      expect(player.playedFiles, hasLength(1));
    });

    test(
      'starting past a gap leaves the episode partial, not completed',
      () async {
        // Starting mid-episode only generates from that point on, so segments
        // before the start position stay missing. Marking the episode completed
        // would make the file browser show it as fully generated and let an MP3
        // export silently drop the ungenerated prefix.
        const text = '文1。文2。文3。文4。文5。';
        final episodeId = await repository.createEpisode(
          fileName: '0001_テスト.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
          textHash: _computeTextHash(text),
        );
        for (var i = 0; i < 2; i++) {
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: i,
            text: '文${i + 1}。',
            textOffset: i * 3,
            textLength: 3,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
        }

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
          startOffset: 12, // segment 4; segments 2 and 3 stay ungenerated
        );

        expect(
          outcome,
          TtsStartOutcome.completed,
          reason: 'the run itself finished without failure or user stop',
        );
        final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
        expect(
          episode!.status,
          TtsEpisodeStatus.partial,
          reason: 'segments 2 and 3 were skipped, so the episode is not done',
        );
      },
    );

    test('a run covering every segment still completes the episode', () async {
      const text = '文1。文2。文3。';

      final isolate = _FakeTtsIsolate();
      final player = _AutoCompleteAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      await controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: text,
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      final episode = await repository.findEpisodeByFileName('0001_テスト.txt');
      expect(episode!.status, TtsEpisodeStatus.completed);
    });

    test(
      'start offset before the first segment falls back to segment 0',
      () async {
        // A leading full-width space pushes the first segment's offset to 1.
        const text = '　文1。文2。';

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(modelDir: '/models'),
          startOffset: 0,
        );

        expect(isolate.synthesizeRequests, ['文1。', '文2。']);
        expect(player.playedFiles, hasLength(2));
      },
    );

    test(
      'on-demand generation treats empty ref_wav_path as no reference',
      () async {
        const text = '文1。文2。';
        final episodeId = await repository.createEpisode(
          fileName: '0001_テスト.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
          textHash: _computeTextHash(text),
        );
        // Segment 0: has empty ref_wav_path (user chose "なし")
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文1。',
          textOffset: 0,
          textLength: 3,
          refWavPath: '',
        );
        // Segment 1: no DB record, should use global ref_wav_path

        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: '0001_テスト.txt',
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/global.wav',
          ),
        );

        expect(isolate.synthesizeRequests, hasLength(2));
        // Segment 0: empty ref_wav_path should become null (no reference)
        expect(isolate.synthesizeRefWavPaths[0], isNull);
        // Segment 1: should use global ref_wav_path
        expect(isolate.synthesizeRefWavPaths[1], '/voices/global.wav');
      },
    );

    test('stop resets generation progress provider', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。文3。',
        fileName: '0001_テスト.txt',
        config: _qwen3Config(modelDir: '/models'),
      );

      // Wait for playback to start (generation sets progress)
      await _pumpUntil(() => player.isPlaying);

      // Verify progress was set during generation
      final progressBefore = container.read(ttsGenerationProgressProvider);
      expect(progressBefore.total, greaterThan(0));

      await controller.stop();
      await future;

      // Generation progress should be reset to zero
      final progressAfter = container.read(ttsGenerationProgressProvider);
      expect(progressAfter.current, 0);
      expect(progressAfter.total, 0);
    });

    group('model readiness precondition', () {
      // The play and generate buttons share this entry point, and a fully
      // generated episode plays straight from the DB without ever loading a
      // model. Refusing to start on stale models must therefore happen where
      // the model is actually loaded, not at the button.
      test('plays existing audio even when the models are not ready', () async {
        final isolate = _FakeTtsIsolate();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: _AutoCompleteAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        // First pass generates and stores the audio.
        await controller.start(
          resolveRefWavPath: null,
          text: 'こんにちは。',
          fileName: 'cached.txt',
          config: _qwen3Config(),
          modelsReady: true,
        );

        final replayIsolate = _FakeTtsIsolate();
        final replay = TtsStreamingController(
          read: container.read,
          ttsIsolate: replayIsolate,
          audioPlayer: _AutoCompleteAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await replay.start(
          resolveRefWavPath: null,
          text: 'こんにちは。',
          fileName: 'cached.txt',
          config: _qwen3Config(),
          modelsReady: false,
        );

        expect(outcome, TtsStartOutcome.completed);
        expect(
          replayIsolate.loadModelCalls,
          isEmpty,
          reason: 'cached playback must not need the model at all',
        );
      });

      test(
        'plays the generated part, then stops at the first ungenerated one',
        () async {
          // Generate only the first sentence, by stopping the run after it.
          final seedIsolate = _FakeTtsIsolate();
          final seed = TtsStreamingController(
            read: container.read,
            ttsIsolate: seedIsolate,
            audioPlayer: _AutoCompleteAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );
          await seed.start(
            text: '文1。文2。',
            fileName: 'mixed.txt',
            config: _qwen3Config(),
            modelsReady: true,
            resolveRefWavPath: null,
          );
          final episode = await repository.findEpisodeByFileName('mixed.txt');
          final segments = await repository.getSegments(episode!.id);
          // Re-storing the same text is the app's own "this segment needs
          // regenerating" path: it clears audio_data without touching the text.
          await repository.updateSegmentText(
            episode.id,
            segments.last.segmentIndex,
            segments.last.text,
          );

          final isolate = _FakeTtsIsolate();
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          final outcome = await controller.start(
            text: '文1。文2。',
            fileName: 'mixed.txt',
            config: _qwen3Config(),
            modelsReady: false,
            resolveRefWavPath: null,
          );

          expect(outcome, TtsStartOutcome.modelNotReady);
          expect(
            player.playedFiles,
            hasLength(1),
            reason: 'the already generated segment still plays',
          );
          expect(isolate.loadModelCalls, isEmpty);
        },
      );

      test('refuses to synthesize when the models are not ready', () async {
        final isolate = _FakeTtsIsolate();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: _AutoCompleteAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          text: 'まだ生成していません。',
          fileName: 'stale_models.txt',
          config: _qwen3Config(),
          modelsReady: false,
        );

        expect(outcome, TtsStartOutcome.modelNotReady);
        expect(
          isolate.loadModelCalls,
          isEmpty,
          reason: 'an incompatible model must not reach the native runner',
        );
        expect(isolate.synthesizeRequests, isEmpty);
      });
    });

    group('failure handling (F101)', () {
      test('model-load failure with no audio deletes the episode and returns '
          'failed', () async {
        final isolate = _FakeTtsIsolate()..failModelLoad = true;
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。',
          fileName: 'fail_load.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(outcome, TtsStartOutcome.failed);
        final episode = await repository.findEpisodeByFileName('fail_load.txt');
        expect(
          episode,
          isNull,
          reason:
              'a zero-audio failure must delete the episode so the UI '
              'reverts to none rather than showing a phantom ready episode',
        );
      });

      test('mid-stream synthesis failure keeps partial status, preserves '
          'generated segments, and returns failed', () async {
        final isolate = _FakeTtsIsolate()..failSynthesisOnCall = 3;
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。文3。文4。文5。',
          fileName: 'fail_mid.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(outcome, TtsStartOutcome.failed);
        final episode = await repository.findEpisodeByFileName('fail_mid.txt');
        expect(episode, isNotNull);
        expect(episode!.status, TtsEpisodeStatus.partial);

        final segments = await repository.getSegments(episode.id);
        final withAudio = segments.where((s) => s.audioData != null).toList();
        expect(
          withAudio,
          hasLength(2),
          reason: 'the 2 segments generated before the failure are kept',
        );
      });

      test('a synthesis failure leaves the native cause readable after start() '
          'returns, even though start() disposes the session', () async {
        final isolate = _FakeTtsIsolate()
          ..failSynthesisOnCall = 1
          ..synthesisErrorMessage =
              'unsupported WAV encoding (need PCM16, PCM24, or float32)';
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。',
          fileName: 'cause.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(outcome, TtsStartOutcome.failed);
        expect(
          controller.lastFailureReason,
          contains('unsupported WAV encoding'),
        );
      });

      test(
        'a model-load failure leaves its reason for the notification',
        () async {
          final isolate = _FakeTtsIsolate()..failModelLoad = true;
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          final outcome = await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。文2。',
            fileName: 'load_reason.txt',
            config: _qwen3Config(modelDir: '/models'),
          );

          expect(outcome, TtsStartOutcome.failed);
          expect(controller.lastFailureReason, 'model load failed');
        },
      );

      test(
        'a stop during the model load is not reported as a failure',
        () async {
          final isolate = _FakeTtsIsolate()..blockModelLoad = true;
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: _AutoCompleteAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          final future = controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。文2。',
            fileName: 'stop_during_load.txt',
            config: _qwen3Config(modelDir: '/models'),
          );
          await _pumpUntil(() => isolate.loadModelCalls.isNotEmpty);
          await controller.stop();

          expect(await future, TtsStartOutcome.stopped);
          expect(controller.lastFailureReason, isNull);
        },
      );

      test('a completed run leaves no failure reason', () async {
        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。',
          fileName: 'clean.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(outcome, TtsStartOutcome.completed);
        expect(controller.lastFailureReason, isNull);
      });

      test('a user stop leaves no failure reason', () async {
        final isolate = _FakeTtsIsolate();
        final player = _ManualAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final future = controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。文3。',
          fileName: 'stop_no_reason.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        await _pumpUntil(() => player.isPlaying);
        await controller.stop();

        expect(await future, TtsStartOutcome.stopped);
        expect(
          controller.lastFailureReason,
          isNull,
          reason: 'a stop is not a failure and must not look like one',
        );
      });

      test(
        'user stop returns stopped (not failed) and keeps partial status',
        () async {
          final isolate = _FakeTtsIsolate();
          final player = _ManualAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          final future = controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。文2。文3。',
            fileName: 'stop.txt',
            config: _qwen3Config(modelDir: '/models'),
          );

          await _pumpUntil(() => player.isPlaying);
          await controller.stop();
          final outcome = await future;

          expect(
            outcome,
            TtsStartOutcome.stopped,
            reason: 'a user stop must be distinguished from an engine failure',
          );
          final episode = await repository.findEpisodeByFileName('stop.txt');
          expect(
            episode,
            isNotNull,
            reason: 'a stop must never delete the episode',
          );
          expect(episode!.status, TtsEpisodeStatus.partial);
        },
      );

      test('successful run returns completed', () async {
        final isolate = _FakeTtsIsolate();
        final player = _AutoCompleteAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

        final outcome = await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。',
          fileName: 'ok.txt',
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(outcome, TtsStartOutcome.completed);
        final episode = await repository.findEpisodeByFileName('ok.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
      });
    });
  });

  group('buffer drain on last segment', () {
    test(
      'waits for buffer drain delay before disposing after last segment',
      () async {
        final isolate = _FakeTtsIsolate();
        final player = _ManualAudioPlayer();
        final controller = TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: const Duration(milliseconds: 100),
        );

        final future = controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: 'テスト。',
          fileName: 'drain_test.txt',
          config: _qwen3Config(),
        );

        // Wait for segment to start playing
        await _pumpUntil(() => player.isPlaying);

        // Simulate completion of the only (last) segment
        player.simulateCompletion();

        // Immediately after completion, player should NOT be disposed yet
        // because buffer drain delay (100ms) hasn't elapsed
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(
          player.isDisposed,
          isFalse,
          reason: 'Player should not be disposed before buffer drain delay',
        );

        // Wait for the full drain delay + cleanup
        await future;

        // Now player should be disposed
        expect(player.isDisposed, isTrue);
      },
    );

    test('does not call pause() after last segment drain', () async {
      final isolate = _FakeTtsIsolate();
      final player = _ManualAudioPlayer();
      final controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );

      final future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: 'セグメント一。セグメント二。',
        fileName: 'no_pause_last.txt',
        config: _qwen3Config(),
      );

      // Play through both segments
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion(); // first segment done
      await _pumpUntil(() => player.playedFiles.length == 2);

      // After first (intermediate) segment: pause should have been called
      expect(player.pauseCount, 1);

      player.simulateCompletion(); // last segment done
      await future;

      // pause should NOT have been called again for the last segment
      expect(
        player.pauseCount,
        1,
        reason: 'last segment should not call pause()',
      );
      expect(player.isDisposed, isTrue);
    });

    group('skipped segments', () {
      /// Seeds an episode matching [text] so `start()` reuses its rows.
      Future<int> seedEpisode(String text, String fileName) =>
          repository.createEpisode(
            fileName: fileName,
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
            textHash: _computeTextHash(text),
          );

      TtsStreamingController buildController(
        _FakeTtsIsolate isolate,
        _AutoCompleteAudioPlayer player, {
        TtsDictionaryRepository? dict,
      }) => TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
        dictionaryRepository: dict,
      );

      test('a skipped segment without audio is not synthesized', () async {
        const text = '文1。文2。文3。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '文2。',
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        final isolate = _FakeTtsIsolate();
        final controller = buildController(isolate, _AutoCompleteAudioPlayer());

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        expect(isolate.synthesizeRequests, ['文1。', '文3。']);
      });

      test('a skipped segment holding audio is not played', () async {
        const text = '文1。文2。文3。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        for (var i = 0; i < 3; i++) {
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: i,
            text: '文${i + 1}。',
            textOffset: i * 4,
            textLength: 3,
            audioData: _makeWavBytes(),
            sampleCount: 5,
            skip: i == 1,
          );
        }

        final player = _AutoCompleteAudioPlayer();
        final controller = buildController(_FakeTtsIsolate(), player);

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        // Skipping keeps the recording, so its presence cannot decide
        // whether the segment is played.
        expect(player.playedFiles, hasLength(2));
        expect(player.playedFiles.any((p) => p.endsWith('_1.wav')), isFalse);
      });

      test('skipped segments are excluded from the generation total', () async {
        const text = '文1。文2。文3。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '文2。',
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        final totals = <int>[];
        container.listen(ttsGenerationProgressProvider, (_, next) {
          totals.add(next.total);
        });

        final controller = buildController(
          _FakeTtsIsolate(),
          _AutoCompleteAudioPlayer(),
        );
        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        expect(totals, isNotEmpty);
        expect(
          totals.every((t) => t == 2),
          isTrue,
          reason: 'progress must count only the work actually performed',
        );
      });

      test('an episode containing skips still reaches completed', () async {
        const text = '文1。文2。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '文2。',
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        final controller = buildController(
          _FakeTtsIsolate(),
          _AutoCompleteAudioPlayer(),
        );
        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        final episode = await repository.findEpisodeByFileName('ep01.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
      });

      test(
        'a trailing skipped segment does not steal the last-segment drain',
        () async {
          const text = '文1。文2。';
          final episodeId = await seedEpisode(text, 'ep01.txt');
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: '文1。',
            textOffset: 0,
            textLength: 3,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 1,
            text: '文2。',
            textOffset: 4,
            textLength: 3,
            skip: true,
          );

          final player = _ManualAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: _FakeTtsIsolate(),
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          final future = controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: text,
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          await _pumpUntil(() => player.isPlaying);
          player.simulateCompletion();
          await future;

          // Segment 0 is the last audible one — the skipped segment 1 never
          // plays. Treating 0 as intermediate would pause the player instead
          // of letting the output buffer drain, clipping its tail.
          expect(player.playedFiles, hasLength(1));
          expect(
            player.pauseCount,
            0,
            reason: 'the last audible segment must not be paused',
          );
        },
      );

      test(
        'a discovered blank segment still advances generation progress',
        () async {
          await dictRepository.addEntry('――‐', '');

          final progress = <(int, int)>[];
          container.listen(ttsGenerationProgressProvider, (_, next) {
            progress.add((next.current, next.total));
          });

          final controller = buildController(
            _FakeTtsIsolate(),
            _AutoCompleteAudioPlayer(),
            dict: dictRepository,
          );
          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。\n――‐\n文3。',
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          // The blank segment has no DB row, so it was counted in the total.
          // If it does not advance the counter, progress stalls short of the
          // total and the UI never shows completion.
          expect(progress.last, (3, 3));
        },
      );

      test(
        'a failed run holding only skipped rows deletes the episode',
        () async {
          await dictRepository.addEntry('――‐', '');

          final isolate = _FakeTtsIsolate()..failSynthesisOnCall = 1;
          final controller = buildController(
            isolate,
            _AutoCompleteAudioPlayer(),
            dict: dictRepository,
          );

          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '――‐\n文2。',
            fileName: 'ep01.txt',
            config: _qwen3Config(),
          );

          // Segment 0 was recorded as skipped and segment 1 failed, so no audio
          // exists. Keeping the episode would show a "partially generated"
          // badge for a file with nothing in it.
          expect(await repository.findEpisodeByFileName('ep01.txt'), isNull);
        },
      );

      test('a failed run holding real audio preserves the episode', () async {
        const text = '文1。文2。文3。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '文2。',
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        // Segment 0 synthesizes (call 1), segment 1 is skipped without a
        // call, segment 2 fails (call 2).
        final isolate = _FakeTtsIsolate()..failSynthesisOnCall = 2;
        final controller = buildController(isolate, _AutoCompleteAudioPlayer());

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        // The counterpart of the delete case: real audio exists, so the
        // episode must survive the failure rather than be thrown away.
        final episode = await repository.findEpisodeByFileName('ep01.txt');
        expect(episode, isNotNull);
        expect(episode!.status, TtsEpisodeStatus.partial);
      });

      test('a skipped segment leaves the highlight untouched', () async {
        const text = '文1。文2。文3。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        for (var i = 0; i < 3; i++) {
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: i,
            text: '文${i + 1}。',
            textOffset: i * 4,
            textLength: 3,
            audioData: _makeWavBytes(),
            sampleCount: 5,
            skip: i == 1,
          );
        }

        final starts = <int>[];
        container.listen(ttsHighlightRangeProvider, (_, next) {
          if (next != null) starts.add(next.start);
        });

        final controller = buildController(
          _FakeTtsIsolate(),
          _AutoCompleteAudioPlayer(),
        );
        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        // Segment 1's range (offset 4) must never be highlighted: the reader
        // would see the cursor land on a line that is never read aloud.
        expect(starts, [0, 8]);
      });

      test(
        'an episode with an untouched earlier segment stays partial',
        () async {
          const text = '文1。文2。文3。';
          final episodeId = await seedEpisode(text, 'ep01.txt');
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 2,
            text: '文3。',
            textOffset: 8,
            textLength: 3,
            skip: true,
          );

          final controller = buildController(
            _FakeTtsIsolate(),
            _AutoCompleteAudioPlayer(),
          );
          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: text,
            fileName: 'ep01.txt',
            config: _qwen3Config(),
            startOffset: 4, // start at segment 1, leaving segment 0 untouched
          );

          // Segments 1 (audio) and 2 (skipped) are satisfied, but segment 0
          // was never reached — claiming "completed" would let an export
          // silently drop the missing prefix.
          final episode = await repository.findEpisodeByFileName('ep01.txt');
          expect(episode!.status, TtsEpisodeStatus.partial);
        },
      );

      test('a stored blank row also advances generation progress', () async {
        const text = '文1。文2。';
        final episodeId = await seedEpisode(text, 'ep01.txt');
        // How a line was silenced before skip existed: clear its text.
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '',
          textOffset: 0,
          textLength: 3,
        );

        final progress = <(int, int)>[];
        container.listen(ttsGenerationProgressProvider, (_, next) {
          progress.add((next.current, next.total));
        });

        final controller = buildController(
          _FakeTtsIsolate(),
          _AutoCompleteAudioPlayer(),
        );
        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: text,
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        // The stored blank row is unskipped, so it was counted in the total.
        expect(progress.last, (2, 2));
      });

      test('a dictionary-emptied segment is recorded as skipped, not sent '
          'to the engine', () async {
        await dictRepository.addEntry('――‐', '');

        final isolate = _FakeTtsIsolate();
        final controller = buildController(
          isolate,
          _AutoCompleteAudioPlayer(),
          dict: dictRepository,
        );

        await controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '――‐\n文2。',
          fileName: 'ep01.txt',
          config: _qwen3Config(),
        );

        // The blank segment must neither reach the engine nor abort the run.
        expect(isolate.synthesizeRequests, ['文2。']);

        final episode = await repository.findEpisodeByFileName('ep01.txt');
        final stored = await repository.getSegmentByIndex(episode!.id, 0);
        expect(stored.skip, isTrue);
        expect(stored.audioData, isNull);
      });
    });

    group('engine config dispatch', () {
      test(
        'start with PiperEngineConfig loads piper engine with piper params',
        () async {
          final isolate = _FakeTtsIsolate();
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。',
            fileName: 'piper_test.txt',
            config: _piperConfig(
              modelDir: '/models/piper/voice.onnx',
              dicDir: '/models/piper/open_jtalk_dic',
              lengthScale: 0.9,
              noiseScale: 0.5,
              noiseW: 0.7,
            ),
          );

          expect(isolate.loadModelCalls, hasLength(1));
          final call = isolate.loadModelCalls.first;
          expect(call.engineType, TtsEngineType.piper);
          expect(call.modelDir, '/models/piper/voice.onnx');
          expect(call.dicDir, '/models/piper/open_jtalk_dic');
          expect(call.lengthScale, 0.9);
          expect(call.noiseScale, 0.5);
          expect(call.noiseW, 0.7);
        },
      );

      test(
        'start with Qwen3EngineConfig loads qwen3 engine with qwen3 params',
        () async {
          final isolate = _FakeTtsIsolate();
          final player = _AutoCompleteAudioPlayer();
          final controller = TtsStreamingController(
            read: container.read,
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            bufferDrainDelay: Duration.zero,
          );

          await controller.start(
            resolveRefWavPath: null,
            modelsReady: true,
            text: '文1。',
            fileName: 'qwen3_test.txt',
            config: _qwen3Config(
              modelDir: '/models/qwen3',
              languageId: 2050,
              embeddingCacheDir: '/cache/embeddings',
            ),
          );

          expect(isolate.loadModelCalls, hasLength(1));
          final call = isolate.loadModelCalls.first;
          expect(call.engineType, TtsEngineType.qwen3);
          expect(call.modelDir, '/models/qwen3');
          expect(call.languageId, 2050);
          expect(call.embeddingCacheDir, '/cache/embeddings');
        },
      );
    });
  });

  // A pause that lands while no segment is sounding must hold the loop until
  // resume. Before this, the loop went on to the next segment once the drain
  // delay ran out, so a pause from the lock screen between two sentences was
  // ignored.
  group('pause between segments', () {
    late _FakeTtsIsolate isolate;
    late _ManualAudioPlayer player;
    late TtsStreamingController controller;

    String segmentFile(int index) => '${tempDir.path}/tts_streaming_$index.wav';

    setUp(() {
      isolate = _FakeTtsIsolate();
      player = _ManualAudioPlayer();
      controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: const Duration(milliseconds: 50),
      );
    });

    Future<TtsStartOutcome> startTwoSegments() => controller.start(
      resolveRefWavPath: null,
      modelsReady: true,
      text: '文1。文2。',
      fileName: 'gap.txt',
      config: _qwen3Config(),
    );

    /// Finishes segment 0 and pauses while its drain delay is pending, i.e.
    /// after it has stopped sounding and before segment 1 starts.
    Future<void> pauseInGap() async {
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();
      await controller.pause();
    }

    test('a pause in the gap keeps the next segment from starting', () async {
      final future = startTwoSegments();
      await pauseInGap();

      // Well past the drain delay and segment 1's synthesis.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(player.playedFiles, [segmentFile(0)]);
      expect(container.read(ttsPlaybackStateProvider), TtsPlaybackState.paused);

      await controller.stop();
      await future;
    });

    test('resume from a held gap starts the next segment once', () async {
      final future = startTwoSegments();
      await pauseInGap();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length >= 2);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Segment 0 is not sounded again by the resume.
      expect(player.playedFiles, [segmentFile(0), segmentFile(1)]);
      expect(
        container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.playing,
      );

      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('a pause while waiting for synthesis stores the segment but holds '
        'it', () async {
      final future = startTwoSegments();
      await _pumpUntil(() => player.isPlaying);
      isolate.holdSynthesis = true;
      player.simulateCompletion();
      await _pumpUntil(
        () =>
            container.read(ttsPlaybackStateProvider) ==
            TtsPlaybackState.waiting,
      );

      await controller.pause();
      isolate.releaseSynthesis();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      final episode = await repository.findEpisodeByFileName('gap.txt');
      final segments = await repository.getSegments(episode!.id);
      expect(segments.where((s) => s.audioData != null), hasLength(2));
      expect(player.playedFiles, [segmentFile(0)]);
      expect(container.read(ttsPlaybackStateProvider), TtsPlaybackState.paused);

      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length == 2);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('stop during a held pause ends playback and cleans up', () async {
      final future = startTwoSegments();
      await pauseInGap();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      await controller.stop();
      expect(
        await future.timeout(const Duration(seconds: 2)),
        TtsStartOutcome.stopped,
      );
      expect(
        container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.stopped,
      );
      expect(
        tempDir.listSync().where(
          (f) => f.uri.pathSegments.last.startsWith('tts_streaming_'),
        ),
        isEmpty,
      );
    });

    test('stop while a sentence is being written leaves no file', () async {
      final writing = Completer<void>();
      final release = Completer<void>();
      final future = IOOverrides.runZoned(
        startTwoSegments,
        createFile: (path) => _HeldFile(
          Zone.root.run(() => File(path)),
          writing: writing,
          release: release.future,
        ),
      );
      await writing.future;

      await controller.stop();
      release.complete();
      expect(await future, TtsStartOutcome.stopped);
      expect(tempDir.listSync().where((f) => f.path.endsWith('.wav')), isEmpty);
    });
  });

  // The system pauses the player itself for a call or unplugged headphones,
  // and may resume it afterwards. The playback state has to follow, or the
  // screen and the lock screen claim it is playing while it is silent.
  group('pauses made by the system', () {
    late _FakeTtsIsolate isolate;
    late _ManualAudioPlayer player;
    late TtsStreamingController controller;

    String segmentFile(int index) => '${tempDir.path}/tts_streaming_$index.wav';

    TtsStreamingController build(_ManualAudioPlayer p) =>
        TtsStreamingController(
          read: container.read,
          ttsIsolate: isolate,
          audioPlayer: p,
          repository: repository,
          tempDirPath: tempDir.path,
          bufferDrainDelay: Duration.zero,
        );

    setUp(() {
      isolate = _FakeTtsIsolate();
      player = _ManualAudioPlayer();
      controller = build(player);
    });

    Future<TtsStartOutcome> startTwoSegments() => controller.start(
      resolveRefWavPath: null,
      modelsReady: true,
      text: '文1。文2。',
      fileName: 'system.txt',
      config: _qwen3Config(),
    );

    TtsPlaybackState state() => container.read(ttsPlaybackStateProvider);

    test('a system pause shows as paused and its resume as playing', () async {
      final future = startTwoSegments();
      await _pumpUntil(() => player.isPlaying);
      final highlight = container.read(ttsHighlightRangeProvider);

      player.simulateSystemPause();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      expect(container.read(ttsHighlightRangeProvider), highlight);

      player.simulateSystemResume();
      await _pumpUntil(() => state() == TtsPlaybackState.playing);

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(player.playedFiles, [segmentFile(0), segmentFile(1)]);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('the reader resumes a system pause from the same segment', () async {
      final future = startTwoSegments();
      await _pumpUntil(() => player.isPlaying);
      player.simulateSystemPause();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);

      await controller.resume();
      expect(player.isPlaying, isTrue);
      expect(player.playedFiles, [segmentFile(0), segmentFile(0)]);
      expect(state(), TtsPlaybackState.playing);

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 3);
      expect(player.playedFiles.last, segmentFile(1));
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('the pause between segments is not taken for a system one', () async {
      final seen = <TtsPlaybackState>[];
      container.listen(ttsPlaybackStateProvider, (_, next) => seen.add(next));
      final future = startTwoSegments();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 2);
      player.simulateCompletion();
      await future;

      expect(seen, isNot(contains(TtsPlaybackState.paused)));
    });

    test(
      'a segment that cannot start shows as paused and can be resumed',
      () async {
        final failing = _ActivationFailingAudioPlayer();
        controller = build(failing);
        final future = startTwoSegments();
        await _pumpUntil(() => failing.isPlaying);
        failing.failNextPlay = true;
        failing.simulateCompletion();
        await _pumpUntil(() => state() == TtsPlaybackState.paused);
        expect(failing.isPlaying, isFalse);

        await controller.resume();
        expect(failing.isPlaying, isTrue);
        expect(failing.playedFiles.last, segmentFile(1));
        failing.simulateCompletion();
        expect(await future, TtsStartOutcome.completed);
      },
    );

    test('a reader pause stays paused through an interruption', () async {
      final future = startTwoSegments();
      await _pumpUntil(() => player.isPlaying);
      await controller.pause();

      player.simulateSystemPause();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(state(), TtsPlaybackState.paused);
      expect(player.isPlaying, isFalse);

      await controller.resume();
      expect(state(), TtsPlaybackState.playing);
      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 3);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });
  });

  // iOS is reported to refuse GPU work from the background, and Irodori-TTS
  // synthesizes on the GPU. In the background the pipeline therefore pauses
  // at a segment with no audio instead of synthesizing it, and a synthesis
  // that the move to the background cut off is tried again on return.
  group('synthesis and the background', () {
    late _FakeForegroundGate gate;
    late _FakeTtsIsolate isolate;
    late List<_FakeTtsIsolate> laterIsolates;
    late _ManualAudioPlayer player;
    late TtsStreamingController controller;

    const text = '文1。文2。文3。';
    const fileName = 'background.txt';

    String segmentFile(int index) => '${tempDir.path}/tts_streaming_$index.wav';
    TtsPlaybackState state() => container.read(ttsPlaybackStateProvider);

    setUp(() {
      gate = _FakeForegroundGate();
      isolate = _FakeTtsIsolate();
      laterIsolates = [];
      player = _ManualAudioPlayer();
      controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
        foregroundGate: gate,
        isolateFactory: () {
          final next = _FakeTtsIsolate();
          laterIsolates.add(next);
          return next;
        },
      );
    });

    /// Stores audio for the first [count] segments of [text].
    Future<void> storeSegments(int count) async {
      final episodeId = await repository.createEpisode(
        fileName: fileName,
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      for (var i = 0; i < count; i++) {
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: i,
          text: '文${i + 1}。',
          textOffset: i * 3,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
      }
    }

    Future<TtsStartOutcome> start() => controller.start(
      resolveRefWavPath: null,
      modelsReady: true,
      text: text,
      fileName: fileName,
      config: _qwen3Config(),
    );

    Future<int> storedAudioCount() async {
      final episode = await repository.findEpisodeByFileName(fileName);
      return repository.getAudioSegmentCount(episode!.id);
    }

    test('an ungenerated segment reached in the background pauses without '
        'loading a model', () async {
      await storeSegments(1);
      final future = start();
      await _pumpUntil(() => player.isPlaying);

      gate.goBackground();
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(isolate.loadModelCalls, isEmpty);
      expect(isolate.synthesizeRequests, isEmpty);
      expect(player.playedFiles, [segmentFile(0)]);

      await controller.stop();
      expect(await future, TtsStartOutcome.stopped);
      expect(await storedAudioCount(), 1);
    });

    test(
      'resume in the foreground generates the segment and goes on',
      () async {
        await storeSegments(1);
        final future = start();
        await _pumpUntil(() => player.isPlaying);
        gate.goBackground();
        player.simulateCompletion();
        await _pumpUntil(() => state() == TtsPlaybackState.paused);

        gate.goForeground();
        await controller.resume();
        await _pumpUntil(() => player.playedFiles.length == 2);
        expect(isolate.synthesizeRequests, ['文2。']);
        expect(player.playedFiles.last, segmentFile(1));

        player.simulateCompletion();
        await _pumpUntil(() => player.playedFiles.length == 3);
        player.simulateCompletion();
        expect(await future, TtsStartOutcome.completed);
      },
    );

    test('resume while still in the background stays paused', () async {
      await storeSegments(1);
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      gate.goBackground();
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);

      await controller.resume();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(state(), TtsPlaybackState.paused);
      expect(isolate.synthesizeRequests, isEmpty);

      await controller.stop();
      await future;
    });

    test('a synthesis cut off by the background pauses and is tried again '
        'on a fresh worker', () async {
      await storeSegments(1);
      isolate.failSynthesisOnCall = 1;
      isolate.onSynthesize = gate.goBackground;
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(controller.lastFailureReason, isNull);
      expect(await storedAudioCount(), 1);

      gate.goForeground();
      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(isolate.disposed, isTrue);
      expect(laterIsolates, hasLength(1));
      expect(laterIsolates.single.loadModelCalls, hasLength(1));
      expect(laterIsolates.single.synthesizeRequests, ['文2。']);

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 3);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('a move to the background during a model load that succeeds holds '
        'synthesis and keeps the model', () async {
      await storeSegments(1);
      isolate.onLoadModel = gate.goBackground;
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(isolate.synthesizeRequests, isEmpty);

      isolate.onLoadModel = null;
      gate.goForeground();
      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(laterIsolates, isEmpty);
      expect(isolate.loadModelCalls, hasLength(1));
      expect(isolate.synthesizeRequests, ['文2。']);

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 3);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test(
      'a model load cut off by the background pauses instead of failing',
      () async {
        await storeSegments(1);
        isolate.failModelLoad = true;
        isolate.onLoadModel = gate.goBackground;
        final future = start();
        await _pumpUntil(() => player.isPlaying);
        player.simulateCompletion();
        await _pumpUntil(() => state() == TtsPlaybackState.paused);
        await Future<void>.delayed(const Duration(milliseconds: 20));

        gate.goForeground();
        await controller.resume();
        await _pumpUntil(() => player.playedFiles.length == 2);
        expect(laterIsolates.single.synthesizeRequests, ['文2。']);

        player.simulateCompletion();
        await _pumpUntil(() => player.playedFiles.length == 3);
        player.simulateCompletion();
        expect(await future, TtsStartOutcome.completed);
      },
    );

    test('a synthesis that succeeds after the move is kept and played, and '
        'the next ungenerated segment pauses', () async {
      await storeSegments(1);
      isolate.onSynthesize = gate.goBackground;
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();

      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(player.playedFiles.last, segmentFile(1));
      expect(await storedAudioCount(), 2);

      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(isolate.synthesizeRequests, ['文2。']);
      expect(player.playedFiles, hasLength(2));

      await controller.stop();
      await future;
    });

    test('a failure in the foreground is still reported', () async {
      await storeSegments(1);
      isolate.failSynthesisOnCall = 1;
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      player.simulateCompletion();

      expect(await future, TtsStartOutcome.failed);
      expect(controller.lastFailureReason, isNotNull);
    });
  });

  group('pause and resume at the edges of a segment', () {
    late _FakeTtsIsolate isolate;

    TtsStreamingController build(
      TtsAudioPlayer player, {
      Stream<SystemAudioEvent>? systemAudioEvents,
    }) => TtsStreamingController(
      read: container.read,
      ttsIsolate: isolate,
      audioPlayer: player,
      repository: repository,
      tempDirPath: tempDir.path,
      bufferDrainDelay: Duration.zero,
      systemAudioEvents: systemAudioEvents,
    );

    setUp(() => isolate = _FakeTtsIsolate());

    TtsPlaybackState state() => container.read(ttsPlaybackStateProvider);

    Future<TtsStartOutcome> startTwo(TtsStreamingController controller) =>
        controller.start(
          resolveRefWavPath: null,
          modelsReady: true,
          text: '文1。文2。',
          fileName: 'edges.txt',
          config: _qwen3Config(),
        );

    test(
      'a pause while the segment is loading keeps it from sounding',
      () async {
        final player = _SlowLoadingAudioPlayer();
        final controller = build(player);
        final future = startTwo(controller);
        await _pumpUntil(() => player.loading != null);

        await controller.pause();
        player.loading!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(player.isPlaying, isFalse);
        expect(player.playedFiles, isEmpty);
        expect(state(), TtsPlaybackState.paused);

        await controller.resume();
        expect(player.isPlaying, isTrue);
        expect(player.playedFiles, hasLength(1));
        expect(state(), TtsPlaybackState.playing);

        player.simulateCompletion();
        await _pumpUntil(() => player.loading?.isCompleted == false);
        player.loading!.complete();
        await _pumpUntil(() => player.playedFiles.length == 2);
        player.simulateCompletion();
        expect(await future, TtsStartOutcome.completed);
      },
    );

    test('resume mid-segment returns while the segment plays', () async {
      final player = _BlockingPlayAudioPlayer();
      final controller = build(player);
      final future = startTwo(controller);
      await _pumpUntil(() => player.isPlaying);
      await controller.pause();

      await controller.resume().timeout(const Duration(seconds: 1));
      expect(state(), TtsPlaybackState.playing);
      expect(player.isPlaying, isTrue);

      await controller.stop();
      await future;
    });

    test('a system pause between segments holds the next one', () async {
      final player = _ManualAudioPlayer();
      final systemEvents = StreamController<SystemAudioEvent>.broadcast();
      addTearDown(systemEvents.close);
      final controller = build(player, systemAudioEvents: systemEvents.stream);
      final future = startTwo(controller);
      await _pumpUntil(() => player.isPlaying);
      isolate.holdSynthesis = true;
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.waiting);

      // Headphones unplugged while segment 2 is being generated.
      systemEvents.add(SystemAudioEvent.outputLost);
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      isolate.releaseSynthesis();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(player.playedFiles, hasLength(1));

      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length == 2);
      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
    });

    test('a system pause after playback ended changes nothing', () async {
      final player = _AutoCompleteAudioPlayer();
      final systemEvents = StreamController<SystemAudioEvent>.broadcast();
      addTearDown(systemEvents.close);
      final controller = build(player, systemAudioEvents: systemEvents.stream);
      await startTwo(controller);

      systemEvents.add(SystemAudioEvent.outputLost);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(state(), TtsPlaybackState.stopped);
    });
  });

  group('an interruption between two segments', () {
    late _FakeTtsIsolate isolate;
    late _ManualAudioPlayer player;
    late StreamController<SystemAudioEvent> events;
    late AppLifecycleForegroundGate gate;
    late TtsStreamingController controller;
    late Future<TtsStartOutcome> future;

    TtsPlaybackState state() => container.read(ttsPlaybackStateProvider);

    Future<void> send(SystemAudioEvent event) async {
      events.add(event);
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }

    /// Lets the generation end, and time pass for a segment to start.
    Future<void> generated() async {
      isolate.releaseSynthesis();
      await Future<void>.delayed(const Duration(milliseconds: 30));
    }

    /// Plays the first of two segments; the second is being generated.
    setUp(() async {
      isolate = _FakeTtsIsolate();
      player = _ManualAudioPlayer();
      events = StreamController.broadcast();
      gate = AppLifecycleForegroundGate();
      controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        isolateFactory: _FakeTtsIsolate.new,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
        foregroundGate: gate,
        systemAudioEvents: events.stream,
      );
      future = controller.start(
        resolveRefWavPath: null,
        modelsReady: true,
        text: '文1。文2。',
        fileName: 'gap.txt',
        config: _qwen3Config(),
      );
      await _pumpUntil(() => player.isPlaying);
      isolate.holdSynthesis = true;
      player.simulateCompletion();
      await _pumpUntil(() => state() == TtsPlaybackState.waiting);
    });

    tearDown(() async {
      await controller.stop();
      isolate.releaseSynthesis();
      await future;
      await events.close();
    });

    test('ends with the next segment playing by itself', () async {
      await send(SystemAudioEvent.interruptionBegan);
      expect(state(), TtsPlaybackState.paused);
      await generated();
      expect(player.playedFiles, hasLength(1));

      await send(SystemAudioEvent.interruptionEndedMayResume);
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(state(), TtsPlaybackState.playing);
    });

    test('stays paused when the system does not allow resuming', () async {
      await send(SystemAudioEvent.interruptionBegan);
      await generated();
      await send(SystemAudioEvent.interruptionEnded);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));

      await controller.resume();
      await _pumpUntil(() => player.playedFiles.length == 2);
    });

    test('does not resume what the reader had paused', () async {
      await controller.pause();
      await send(SystemAudioEvent.interruptionBegan);
      await generated();
      await send(SystemAudioEvent.interruptionEndedMayResume);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));
    });

    test('does not resume after the reader pauses during it', () async {
      await send(SystemAudioEvent.interruptionBegan);
      await controller.pause();
      await generated();
      await send(SystemAudioEvent.interruptionEndedMayResume);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));
    });

    test('does not resume after the headphones are unplugged', () async {
      await send(SystemAudioEvent.interruptionBegan);
      await send(SystemAudioEvent.outputLost);
      await generated();
      await send(SystemAudioEvent.interruptionEndedMayResume);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));
    });

    test('unplugged headphones alone wait for the reader', () async {
      await send(SystemAudioEvent.outputLost);
      await generated();
      await send(SystemAudioEvent.interruptionEndedMayResume);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));
    });

    test('does not resume a playback waiting for the front', () async {
      gate.didChangeAppLifecycleState(AppLifecycleState.paused);
      isolate.failSynthesisOnCall = 2;
      await generated();
      await _pumpUntil(() => state() == TtsPlaybackState.paused);
      await send(SystemAudioEvent.interruptionBegan);
      gate.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await send(SystemAudioEvent.interruptionEndedMayResume);
      expect(state(), TtsPlaybackState.paused);
      expect(player.playedFiles, hasLength(1));
    });
  });

  group('audio read one sentence at a time', () {
    const text = '文1。文2。';
    const fileName = 'one_by_one.txt';
    late _FakeTtsIsolate isolate;
    late _ManualAudioPlayer player;
    late TtsStreamingController controller;
    late int episodeId;

    setUp(() async {
      isolate = _FakeTtsIsolate();
      player = _ManualAudioPlayer();
      controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
      );
      episodeId = await repository.createEpisode(
        fileName: fileName,
        sampleRate: 24000,
        status: TtsEpisodeStatus.completed,
        textHash: _computeTextHash(text),
      );
      for (var i = 0; i < 2; i++) {
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: i,
          text: '文${i + 1}。',
          textOffset: i * 3,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
      }
    });

    Future<TtsStartOutcome> start() => controller.start(
      resolveRefWavPath: null,
      modelsReady: true,
      text: text,
      fileName: fileName,
      config: _qwen3Config(),
    );

    test('a sentence is read when its turn comes, not at the start', () async {
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      final replaced = Uint8List.fromList(List.filled(60, 7));
      await repository.updateSegmentAudio(episodeId, 1, replaced, 8);

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(File(player.playedFiles.last).readAsBytesSync(), replaced);

      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
      expect(isolate.synthesizeRequests, isEmpty);
    });

    test('a sentence whose audio went away meanwhile is generated', () async {
      final future = start();
      await _pumpUntil(() => player.isPlaying);
      await (await database.database).update('tts_segments', {
        'audio_data': null,
        'sample_count': null,
      }, where: 'segment_index = 1');

      player.simulateCompletion();
      await _pumpUntil(() => player.playedFiles.length == 2);
      expect(isolate.synthesizeRequests, ['文2。']);

      player.simulateCompletion();
      expect(await future, TtsStartOutcome.completed);
      expect(await repository.getAudioSegmentCount(episodeId), 2);
    });
  });

  group('continuing into following episodes', () {
    late _FakeTtsIsolate isolate;
    late _ManualAudioPlayer player;
    late TtsStreamingController controller;
    late List<TtsFollowingEpisode> following;
    late List<String> entered;
    late List<TtsPlaybackState> states;

    /// Holds the answer about the next episode back while set.
    Completer<void>? deciding;

    setUp(() {
      isolate = _FakeTtsIsolate();
      player = _ManualAudioPlayer();
      following = [];
      entered = [];
      states = [];
      deciding = null;
      container.listen(ttsPlaybackStateProvider, (_, s) => states.add(s));
      controller = TtsStreamingController(
        read: container.read,
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        bufferDrainDelay: Duration.zero,
        nextEpisode: () async {
          await deciding?.future;
          return following.isEmpty ? null : following.removeAt(0);
        },
      );
    });

    TtsPlaybackState state() => container.read(ttsPlaybackStateProvider);

    Uint8List wav(int value) => Uint8List.fromList(List.filled(60, value));

    /// An episode of two sentences; [audio] of them have audio.
    Future<int> store(
      String name,
      int value, {
      int audio = 2,
      int skipped = 0,
      String text = '文1。文2。',
    }) async {
      final id = await repository.createEpisode(
        fileName: name,
        sampleRate: 24000,
        status: TtsEpisodeStatus.partial,
        textHash: _computeTextHash(text),
      );
      for (var i = 0; i < audio + skipped; i++) {
        await repository.insertSegment(
          episodeId: id,
          segmentIndex: i,
          text: '文${i + 1}。',
          textOffset: i * 3,
          textLength: 3,
          audioData: i < audio ? wav(value + i) : null,
          sampleCount: 8,
          skip: i >= audio,
        );
      }
      return id;
    }

    TtsFollowingEpisode episode(String name, {String text = '文1。文2。'}) =>
        TtsFollowingEpisode(
          fileName: name,
          text: text,
          onEnter: () => entered.add(name),
        );

    Future<TtsStartOutcome> start() => controller.start(
      resolveRefWavPath: null,
      modelsReady: true,
      text: '文1。文2。',
      fileName: '1.txt',
      config: _qwen3Config(),
    );

    Future<void> played(int count) =>
        _pumpUntil(() => player.playedFiles.length == count);

    test('plays on with the same player and never shows as stopped', () async {
      await store('1.txt', 10);
      final second = await store('2.txt', 20);
      following = [episode('2.txt')];
      final future = start();

      final sounded = <int>[];
      for (var i = 1; i <= 4; i++) {
        await played(i);
        sounded.add(File(player.playedFiles.last).readAsBytesSync().first);
        expect(player.isDisposed, isFalse);
        expect(states, isNot(contains(TtsPlaybackState.stopped)));
        player.simulateCompletion();
      }

      expect(await future, TtsStartOutcome.completed);
      expect(sounded, [10, 11, 20, 21]);
      expect(entered, ['2.txt']);
      expect(state(), TtsPlaybackState.stopped);
      expect(player.isDisposed, isTrue);
      final stored = await repository.findEpisodeByFileName('2.txt');
      expect(stored!.id, second);
      expect(stored.status, TtsEpisodeStatus.completed);
      expect(tempDir.listSync().where((f) => f.path.endsWith('.wav')), isEmpty);
    });

    test(
      'the highlight goes away before the next episode is entered',
      () async {
        await store('1.txt', 10);
        await store('2.txt', 20);
        TextRange? atEntry = const TextRange(start: 0, end: 1);
        following = [
          TtsFollowingEpisode(
            fileName: '2.txt',
            text: '文1。文2。',
            onEnter: () => atEntry = container.read(ttsHighlightRangeProvider),
          ),
        ];
        final future = start();
        for (var i = 1; i <= 2; i++) {
          await played(i);
          player.simulateCompletion();
        }
        await played(3);
        expect(atEntry, isNull);
        expect(
          container.read(ttsHighlightRangeProvider),
          const TextRange(start: 0, end: 3),
        );
        await controller.stop();
        await future;
      },
    );

    test('a pause between the episodes holds the next one', () async {
      await store('1.txt', 10);
      await store('2.txt', 20);
      following = [episode('2.txt')];
      deciding = Completer();
      final future = start();
      await played(1);
      player.simulateCompletion();
      await played(2);
      player.simulateCompletion();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      await controller.pause();
      deciding!.complete();
      await _pumpUntil(() => entered.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(player.playedFiles, hasLength(2));
      expect(state(), TtsPlaybackState.paused);

      await controller.resume();
      await played(3);
      expect(state(), TtsPlaybackState.playing);
      await controller.stop();
      expect(await future, TtsStartOutcome.stopped);
    });

    test('a stop between the episodes keeps the next one closed', () async {
      await store('1.txt', 10);
      await store('2.txt', 20);
      following = [episode('2.txt')];
      deciding = Completer();
      final future = start();
      await played(1);
      player.simulateCompletion();
      await played(2);
      player.simulateCompletion();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      await controller.stop();
      deciding!.complete();
      expect(await future, TtsStartOutcome.stopped);
      expect(entered, isEmpty);
      expect(player.playedFiles, hasLength(2));
      expect(state(), TtsPlaybackState.stopped);
    });

    test('a failure does not go on to the next episode', () async {
      following = [episode('2.txt')];
      await store('2.txt', 20);
      isolate.failSynthesisOnCall = 1;
      expect(await start(), TtsStartOutcome.failed);
      expect(entered, isEmpty);
      expect(state(), TtsPlaybackState.stopped);
    });

    test('an episode with nothing to sound is passed through', () async {
      await store('1.txt', 10);
      await store('2.txt', 20, audio: 0, skipped: 2);
      await store('4.txt', 40);
      following = [
        episode('2.txt'),
        episode('3.txt', text: ''),
        episode('4.txt'),
      ];
      final future = start();
      for (var i = 1; i <= 2; i++) {
        await played(i);
        player.simulateCompletion();
      }
      await played(3);
      expect(File(player.playedFiles.last).readAsBytesSync().first, 40);
      expect(entered, ['2.txt', '3.txt', '4.txt']);
      await controller.stop();
      await future;
    });

    test('a move that lands as playback leaves for another is made', () async {
      await store('1.txt', 10);
      await store('2.txt', 20);
      await store('3.txt', 30);
      final deleting = Completer<void>();
      final release = Completer<void>();
      final future = IOOverrides.runZoned(
        start,
        createFile: (path) => _HeldFile(
          Zone.root.run(() => File(path)),
          writing: Completer<void>()..complete(),
          release: Future.value(),
          deleting: deleting,
          releaseDelete: release.future,
        ),
      );
      await played(1);
      controller.moveTo(episode('2.txt'));
      await deleting.future;
      controller.moveTo(episode('3.txt'));
      release.complete();

      await played(2);
      expect(File(player.playedFiles.last).readAsBytesSync().first, 30);
      expect(entered, ['3.txt']);
      await controller.stop();
      expect(await future, TtsStartOutcome.stopped);
    });

    group('only stored audio is used', () {
      /// Plays episode 1 to its end and expects the run to end there.
      Future<void> expectEndsAfterFirst() async {
        final future = start();
        for (var i = 1; i <= 2; i++) {
          await played(i);
          player.simulateCompletion();
        }
        expect(await future, TtsStartOutcome.nextIncomplete);
        expect(entered, isEmpty);
        expect(isolate.loadModelCalls, isEmpty);
        expect(player.playedFiles, hasLength(2));
        expect(state(), TtsPlaybackState.stopped);
      }

      test('a revised episode keeps its audio and is not entered', () async {
        await store('1.txt', 10);
        final id = await store('2.txt', 20);
        following = [episode('2.txt', text: '改稿。文2。')];
        await expectEndsAfterFirst();
        expect(await repository.getAudioSegmentCount(id), 2);
      });

      test('a missing sentence is not generated', () async {
        await store('1.txt', 10);
        final id = await store('2.txt', 20, audio: 1);
        following = [episode('2.txt')];
        await expectEndsAfterFirst();
        expect(await repository.getAudioSegmentCount(id), 1);
      });

      test('an episode without audio is not created', () async {
        await store('1.txt', 10);
        following = [episode('2.txt')];
        await expectEndsAfterFirst();
        expect(await repository.findEpisodeByFileName('2.txt'), isNull);
      });

      test('audio that goes away while the episode plays ends it', () async {
        await store('1.txt', 10);
        await store('2.txt', 20);
        following = [episode('2.txt')];
        final future = start();
        for (var i = 1; i <= 2; i++) {
          await played(i);
          player.simulateCompletion();
        }
        await played(3);
        await (await database.database).update('tts_segments', {
          'audio_data': null,
          'sample_count': null,
        }, where: 'segment_index = 1');
        player.simulateCompletion();
        expect(await future, TtsStartOutcome.nextIncomplete);
        expect(isolate.loadModelCalls, isEmpty);
      });
    });
  });
}

/// A file whose write waits for [release], as on a busy disk.
class _HeldFile implements File {
  _HeldFile(
    this._file, {
    required this.writing,
    required this.release,
    this.deleting,
    this.releaseDelete,
  });

  final File _file;
  final Completer<void> writing;
  final Future<void> release;
  final Completer<void>? deleting;
  final Future<void>? releaseDelete;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    if (!writing.isCompleted) writing.complete();
    await release;
    return _file.writeAsBytes(bytes, mode: mode, flush: flush);
  }

  @override
  Future<bool> exists() => _file.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    if (deleting?.isCompleted == false) deleting!.complete();
    await releaseDelete;
    return _file.delete(recursive: recursive);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<void> _pumpUntil(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition not met within $timeout');
    }
    await Future.delayed(const Duration(milliseconds: 1));
  }
}
