import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_database.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_repository.dart';
import 'package:novel_viewer/features/tts/data/segment_player.dart';
import 'package:novel_viewer/features/tts/data/tts_edit_controller.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_language.dart';
import 'package:novel_viewer/features/tts/data/tts_isolate.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/domain/tts_segment.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/scripted_tts_isolate.dart';

/// Test helper that builds a Qwen3 engine config with sensible defaults so
/// tests can pass `config: _qwen3Config(...)` instead of repeating every field.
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

class FakeTtsIsolate implements TtsIsolate {
  FakeTtsIsolate({this.modelLoadSuccess = true, this.modelLoadError});

  final _responseController = StreamController<TtsIsolateResponse>.broadcast();
  final bool modelLoadSuccess;

  /// The reason a failing load reports, as the worker does.
  final String? modelLoadError;
  bool spawned = false;
  bool disposed = false;
  bool aborted = false;
  final synthesizeRequests = <(String text, String? refWavPath)>[];
  final synthesizeCaptions = <String?>[];

  /// When set, synthesize will not auto-respond.
  Completer<void>? synthesizeGate;

  /// When true, loadModel will not auto-respond.
  bool blockModelLoad = false;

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
    if (blockModelLoad) return;
    Future.microtask(() {
      if (!_responseController.isClosed) {
        _responseController.add(
          ModelLoadedResponse(success: modelLoadSuccess, error: modelLoadError),
        );
      }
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
    synthesizeRequests.add((text, refWavPath));
    synthesizeCaptions.add(caption);
    if (synthesizeGate != null) {
      // Don't auto-respond; wait for gate to be completed externally
      return;
    }
    Future.microtask(() {
      if (!_responseController.isClosed) {
        _responseController.add(
          SynthesisResultResponse(
            audio: Float32List.fromList([0.1, 0.2, 0.3]),
            sampleRate: 24000,
          ),
        );
      }
    });
  }

  void completeSynthesis() {
    _responseController.add(
      SynthesisResultResponse(
        audio: Float32List.fromList([0.1, 0.2, 0.3]),
        sampleRate: 24000,
      ),
    );
  }

  /// Replies to the pending synthesize with a failure. [error] is the native
  /// engine's message, or null for a failure it could not describe.
  void failSynthesis({String? error}) {
    _responseController.add(
      SynthesisResultResponse(audio: null, sampleRate: 24000, error: error),
    );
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

class FakeAudioPlayer implements TtsAudioPlayer {
  final speeds = <double>[];

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  final _stateController = StreamController<TtsPlayerState>.broadcast();
  String? currentFilePath;
  bool isDisposed = false;
  bool autoComplete = true;

  @override
  Stream<TtsPlayerState> get playerStateStream => _stateController.stream;

  @override
  Future<void> setFilePath(String path) async {
    currentFilePath = path;
  }

  @override
  Future<void> play() async {
    _stateController.add(TtsPlayerState.playing);
    if (autoComplete) {
      Future.microtask(() {
        _stateController.add(TtsPlayerState.completed);
      });
    }
  }

  @override
  Future<void> pause() async {
    _stateController.add(TtsPlayerState.paused);
  }

  @override
  Future<void> stop() async {
    _stateController.add(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    _stateController.close();
  }
}

/// Fake player that simulates just_audio's play() guard behavior.
/// play() is a no-op when isPlaying is already true, and isPlaying
/// stays true after completion (matching just_audio 0.9.46).
class RealisticFakeAudioPlayer implements TtsAudioPlayer {
  final speeds = <double>[];

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  final _stateController = StreamController<TtsPlayerState>.broadcast();
  String? currentFilePath;
  bool isDisposed = false;
  bool isPlaying = false;
  final playedFiles = <String>[];

  @override
  Stream<TtsPlayerState> get playerStateStream => _stateController.stream;

  @override
  Future<void> setFilePath(String path) async {
    currentFilePath = path;
  }

  @override
  Future<void> play() async {
    if (isPlaying) return;
    isPlaying = true;
    playedFiles.add(currentFilePath!);
    _stateController.add(TtsPlayerState.playing);
    Future.microtask(() {
      if (isPlaying && !isDisposed) {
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
    _stateController.close();
  }
}

/// Repository that stalls inside the preview's segment read, handing control
/// back to the test in the window between "playback decided to play segment i"
/// and "the player was given the file" — where a stop can arrive with nothing
/// yet playing for it to interrupt.
class GatedReadRepository extends TtsAudioRepository {
  GatedReadRepository(super.database);

  final reachedRead = Completer<void>();
  final releaseRead = Completer<void>();

  @override
  Future<TtsSegment> getSegmentByIndex(int episodeId, int segmentIndex) async {
    if (!reachedRead.isCompleted) {
      reachedRead.complete();
      await releaseRead.future;
    }
    return super.getSegmentByIndex(episodeId, segmentIndex);
  }
}

/// Fake player that never signals completion and announces when `play()` was
/// called, so a test can interrupt playback at a known point rather than
/// guessing how many event-loop turns the preview's DB read and file write take.
class NeverCompletingAudioPlayer implements TtsAudioPlayer {
  final speeds = <double>[];

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  final _stateController = StreamController<TtsPlayerState>.broadcast();
  final playStarted = Completer<void>();

  @override
  Stream<TtsPlayerState> get playerStateStream => _stateController.stream;

  @override
  Future<void> setFilePath(String path) async {}

  @override
  Future<void> play() async {
    if (!playStarted.isCompleted) playStarted.complete();
    _stateController.add(TtsPlayerState.playing);
  }

  @override
  Future<void> pause() async {
    _stateController.add(TtsPlayerState.paused);
  }

  @override
  Future<void> stop() async {
    _stateController.add(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    _stateController.close();
  }
}

/// Spy [SegmentPlayer] that records whether a given preview file still exists
/// at the moment `dispose()` is called. Used to assert that the controller
/// disposes the player BEFORE deleting temporary preview files (F110).
class _OrderSpySegmentPlayer extends SegmentPlayer {
  _OrderSpySegmentPlayer({required super.player, required this.previewPath})
    : super(bufferDrainDelay: Duration.zero);

  final String previewPath;
  bool? previewExistedAtDispose;

  @override
  Future<void> dispose() async {
    previewExistedAtDispose = File(previewPath).existsSync();
    await super.dispose();
  }
}

/// Spy [SegmentPlayer] whose `dispose()` always throws, to verify the
/// controller still cleans up temporary files when player teardown fails.
class _ThrowingSegmentPlayer extends SegmentPlayer {
  _ThrowingSegmentPlayer({required super.player})
    : super(bufferDrainDelay: Duration.zero);

  @override
  Future<void> dispose() async {
    throw StateError('player dispose failed');
  }
}

Uint8List _makeWavBytes() {
  return WavWriter.toBytes(
    audio: Float32List.fromList([0.1, 0.2, 0.3, 0.4, 0.5]),
    sampleRate: 24000,
  );
}

Future<void> _waitUntil(bool Function() condition) async {
  for (var i = 0; i < 500 && !condition(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  expect(condition(), isTrue, reason: 'timed out waiting for the condition');
}

void main() {
  late Directory tempDir;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;
  late TtsDictionaryDatabase dictDatabase;
  late TtsDictionaryRepository dictRepository;
  late FakeTtsIsolate tagIsolate;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    tempDir = Directory.systemTemp.createTempSync('tts_edit_ctrl_test_');
    database = TtsAudioDatabase(tempDir.path);
    repository = TtsAudioRepository(database);
    dictDatabase = TtsDictionaryDatabase(tempDir.path);
    dictRepository = TtsDictionaryRepository(dictDatabase);
  });

  tearDown(() async {
    await database.close();
    await dictDatabase.close();
    tempDir.deleteSync(recursive: true);
  });

  group('TtsEditController', () {
    group('dictionary integration', () {
      test(
        'applies dictionary to new segment text before inserting to DB',
        () async {
          await dictRepository.addEntry('エルリック', 'えるりっく');

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dictRepository,
          );

          await controller.loadSegments(
            text: 'エルリックは勇者だ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );

          // Isolate should receive dictionary-converted text
          expect(isolate.synthesizeRequests.first.$1, contains('えるりっく'));
          expect(isolate.synthesizeRequests.first.$1, isNot(contains('エルリック')));

          // DB should store dictionary-converted text
          final episode = await repository.findEpisodeByFileName('test.txt');
          final segments = await repository.getSegments(episode!.id);
          expect(segments.first.text, contains('えるりっく'));
        },
      );

      test(
        'does not apply dictionary when dictionaryRepository is null',
        () async {
          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'エルリックは勇者だ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );

          expect(isolate.synthesizeRequests.first.$1, contains('エルリック'));
        },
      );

      test('does not re-apply dictionary for segments already in DB', () async {
        await dictRepository.addEntry('エルリック', 'えるりっく');

        // Pre-insert a segment with already-converted text
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'えるりっくは勇者だ。',
          textOffset: 0,
          textLength: 9,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          dictionaryRepository: dictRepository,
        );

        await controller.loadSegments(
          text: 'エルリックは勇者だ。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );

        // The stored text "えるりっくは勇者だ。" should be used as-is, not double-converted
        expect(isolate.synthesizeRequests.first.$1, 'えるりっくは勇者だ。');
      });

      test(
        'loadSegments applies dictionary to ungenerated segment text',
        () async {
          await dictRepository.addEntry('天鳥船', 'アメノトリフネ');

          final controller = TtsEditController(
            ttsIsolate: FakeTtsIsolate(),
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dictRepository,
          );

          await controller.loadSegments(
            text: '天鳥船が飛ぶ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          expect(controller.segments[0].text, 'アメノトリフネが飛ぶ。');
        },
      );

      test(
        'generateSegment updates segment.text to dictionary-converted text',
        () async {
          await dictRepository.addEntry('天鳥船', 'アメノトリフネ');

          final isolate = FakeTtsIsolate();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dictRepository,
          );

          await controller.loadSegments(
            text: '天鳥船が飛ぶ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );

          expect(controller.segments[0].text, 'アメノトリフネが飛ぶ。');
        },
      );

      test(
        'resetSegment restores dictionary-converted text, not raw text',
        () async {
          await dictRepository.addEntry('天鳥船', 'アメノトリフネ');

          final isolate = FakeTtsIsolate();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dictRepository,
          );

          await controller.loadSegments(
            text: '天鳥船が飛ぶ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );
          await controller.resetSegment(0);

          expect(controller.segments[0].text, 'アメノトリフネが飛ぶ。');
          expect(controller.segments[0].hasAudio, false);
          expect(controller.segments[0].dbRecordExists, false);
        },
      );

      test(
        'resetAll restores dictionary-converted text for all segments',
        () async {
          await dictRepository.addEntry('天鳥船', 'アメノトリフネ');

          final isolate = FakeTtsIsolate();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dictRepository,
          );

          await controller.loadSegments(
            text: '天鳥船が飛ぶ。天鳥船は速い。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 1,
            config: _qwen3Config(),
          );
          await controller.resetAll();

          expect(controller.segments[0].text, 'アメノトリフネが飛ぶ。');
          expect(controller.segments[1].text, 'アメノトリフネは速い。');
        },
      );
    });

    // v5 reads [...] and <...> as tags. The novel's own brackets are taken out
    // where the dictionary is applied, before it; text edited on this screen
    // keeps them, so a tag written there directs v5 (design D6).
    group('text tag brackets', () {
      final v5 = _irodoriConfig(variant: IrodoriModelVariant.v5);

      TtsEditController controllerWith({TtsDictionaryRepository? dict}) =>
          TtsEditController(
            ttsIsolate: tagIsolate,
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
            dictionaryRepository: dict,
          );

      setUp(() => tagIsolate = FakeTtsIsolate());

      test('loadSegments strips them for display on v5', () async {
        final controller = controllerWith();

        await controller.loadSegments(
          text: '[注]今日は<b>晴れ</b>。',
          fileName: 'test.txt',
          sampleRate: 48000,
          stripTextTags: true,
        );

        expect(controller.segments[0].text, '注今日はb晴れ/b。');
      });

      test('loadSegments strips them before the dictionary', () async {
        await dictRepository.addEntry('（笑）', '[laughs]');
        final controller = controllerWith(dict: dictRepository);

        await controller.loadSegments(
          text: '（笑）[注]晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
          stripTextTags: true,
        );

        expect(controller.segments[0].text, '[laughs]注晴れ。');
      });

      test('loadSegments keeps them when not asked to strip', () async {
        final controller = controllerWith(dict: dictRepository);

        await controller.loadSegments(
          text: '[注]晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
        );

        expect(controller.segments[0].text, '[注]晴れ。');
      });

      test('an unsaved segment is spoken without them on v5', () async {
        final controller = controllerWith();
        await controller.loadSegments(
          text: '[注]晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: v5,
        );

        expect(tagIsolate.synthesizeRequests.first.$1, '注晴れ。');
      });

      test('an unsaved segment keeps them on another variant', () async {
        final controller = controllerWith(dict: dictRepository);
        await controller.loadSegments(
          text: '[注]晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _irodoriConfig(),
        );

        expect(tagIsolate.synthesizeRequests.first.$1, '[注]晴れ。');
      });

      test('a tag written on this screen reaches v5', () async {
        final controller = controllerWith(dict: dictRepository);
        await controller.loadSegments(
          text: '今日は晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
          stripTextTags: true,
        );
        await controller.updateSegmentText(
          0,
          '[pause]今日は<whisper>晴れ</whisper>。',
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: v5,
        );

        expect(
          tagIsolate.synthesizeRequests.first.$1,
          '[pause]今日は<whisper>晴れ</whisper>。',
        );
      });

      test('resetSegment restores the text without them', () async {
        final controller = controllerWith();
        await controller.loadSegments(
          text: '[注]晴れ。',
          fileName: 'test.txt',
          sampleRate: 48000,
          stripTextTags: true,
        );
        await controller.updateSegmentText(0, '[pause]晴れ。');

        await controller.resetSegment(0);

        expect(controller.segments[0].text, '注晴れ。');
      });

      test('resetAll restores the text without them', () async {
        final controller = controllerWith();
        await controller.loadSegments(
          text: '[注]晴れ。<b>雨</b>。',
          fileName: 'test.txt',
          sampleRate: 48000,
          stripTextTags: true,
        );
        await controller.updateSegmentText(0, '[pause]晴れ。');

        await controller.resetAll();

        expect(controller.segments.map((s) => s.text), ['注晴れ。', 'b雨/b。']);
      });
    });

    group('loadSegments', () {
      test('loads segments from text when no DB records exist', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments, hasLength(2));
        expect(controller.segments[0].text, '今日は天気です。');
        expect(controller.segments[0].hasAudio, false);
        expect(controller.segments[1].text, '散歩に出かけよう。');
      });

      test('merges with existing DB records', () async {
        // Create episode and segment in DB
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '今日はいい天気です。',
          textOffset: 0,
          textLength: 8,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].text, '今日はいい天気です。');
        expect(controller.segments[0].hasAudio, true);
        expect(controller.segments[0].dbRecordExists, true);
        expect(controller.segments[1].text, '散歩に出かけよう。');
        expect(controller.segments[1].hasAudio, false);
      });
    });

    group('per-segment reference audio resolution', () {
      // The stored ref_wav_path is a bare file name; synthesis needs the
      // absolute path under voices/. generateAllUngenerated resolved it and
      // generateSegment did not, so picking anything other than "設定値" for a
      // segment failed with "could not open audio input: Anna.mp3".
      String resolve(String fileName) => '/voices/$fileName';

      Future<TtsEditController> loadedController(FakeTtsIsolate isolate) async {
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
        );
        await controller.loadSegments(
          text: '一つ目の文です。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        return controller;
      }

      test('resolves a segment reference file name to its full path', () async {
        final isolate = FakeTtsIsolate();
        final controller = await loadedController(isolate);
        await controller.updateSegmentRefWavPath(0, 'Anna.mp3');

        await controller.generateSegment(
          segmentIndex: 0,
          config: _qwen3Config(refWavPath: '/voices/Global.wav'),
          resolveRefWavPath: resolve,
        );

        expect(isolate.synthesizeRequests.single.$2, '/voices/Anna.mp3');
      });

      test('a reference the engine cannot read is spoken without one, in '
          'single and bulk generation', () async {
        final config = _irodoriConfig(
          variant: IrodoriModelVariant.v41Mf,
          refWavPath: '/voices/Global.wav',
        );
        final singleIsolate = FakeTtsIsolate();
        final single = await loadedController(singleIsolate);
        await single.updateSegmentRefWavPath(0, 'Anna.flac');
        await single.generateSegment(
          segmentIndex: 0,
          config: config,
          resolveRefWavPath: resolve,
        );

        final bulkIsolate = FakeTtsIsolate();
        final bulk = TtsEditController(
          ttsIsolate: bulkIsolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
        );
        await bulk.loadSegments(
          text: '一つ目の文です。',
          fileName: 'bulk-mf.txt',
          sampleRate: 48000,
        );
        await bulk.updateSegmentRefWavPath(0, 'Anna.flac');
        await bulk.generateAllUngenerated(
          config: config,
          resolveRefWavPath: resolve,
        );

        expect(singleIsolate.synthesizeRequests.single.$2, isNull);
        expect(bulkIsolate.synthesizeRequests.single.$2, isNull);
      });

      test('an MP3 reference is used on the speech.cpp variant, in '
          'single and bulk generation', () async {
        final config = _irodoriConfig(
          variant: IrodoriModelVariant.v41Mf,
          refWavPath: '/voices/Global.wav',
        );
        final singleIsolate = FakeTtsIsolate();
        final single = await loadedController(singleIsolate);
        await single.updateSegmentRefWavPath(0, 'Anna.mp3');
        await single.generateSegment(
          segmentIndex: 0,
          config: config,
          resolveRefWavPath: resolve,
        );

        final bulkIsolate = FakeTtsIsolate();
        final bulk = TtsEditController(
          ttsIsolate: bulkIsolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
        );
        await bulk.loadSegments(
          text: '一つ目の文です。',
          fileName: 'bulk-mf-mp3.txt',
          sampleRate: 48000,
        );
        await bulk.updateSegmentRefWavPath(0, 'Anna.mp3');
        await bulk.generateAllUngenerated(
          config: config,
          resolveRefWavPath: resolve,
        );

        expect(singleIsolate.synthesizeRequests.single.$2, '/voices/Anna.mp3');
        expect(bulkIsolate.synthesizeRequests.single.$2, '/voices/Anna.mp3');
      });

      test('single and bulk generation pass the same reference path', () async {
        final singleIsolate = FakeTtsIsolate();
        final single = await loadedController(singleIsolate);
        await single.updateSegmentRefWavPath(0, 'Anna.mp3');
        await single.generateSegment(
          segmentIndex: 0,
          config: _qwen3Config(refWavPath: '/voices/Global.wav'),
          resolveRefWavPath: resolve,
        );

        final bulkIsolate = FakeTtsIsolate();
        final bulk = TtsEditController(
          ttsIsolate: bulkIsolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
        );
        await bulk.loadSegments(
          text: '一つ目の文です。',
          fileName: 'bulk.txt',
          sampleRate: 24000,
        );
        await bulk.updateSegmentRefWavPath(0, 'Anna.mp3');
        await bulk.generateAllUngenerated(
          config: _qwen3Config(refWavPath: '/voices/Global.wav'),
          resolveRefWavPath: resolve,
        );

        expect(
          singleIsolate.synthesizeRequests.single.$2,
          bulkIsolate.synthesizeRequests.single.$2,
        );
      });

      test(
        'an explicit "none" does not fall back to the global setting',
        () async {
          final isolate = FakeTtsIsolate();
          final controller = await loadedController(isolate);
          await controller.updateSegmentRefWavPath(0, '');

          await controller.generateSegment(
            segmentIndex: 0,
            config: _qwen3Config(refWavPath: '/voices/Global.wav'),
            resolveRefWavPath: resolve,
          );

          expect(isolate.synthesizeRequests.single.$2, isNull);
        },
      );

      test('"設定値" uses the resolved global reference path', () async {
        final isolate = FakeTtsIsolate();
        final controller = await loadedController(isolate);

        await controller.generateSegment(
          segmentIndex: 0,
          config: _qwen3Config(refWavPath: '/voices/Global.wav'),
          resolveRefWavPath: resolve,
        );

        expect(isolate.synthesizeRequests.single.$2, '/voices/Global.wav');
      });
    });

    group('generateSegment', () {
      test('loads model on first generation and generates audio', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final result = await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(result, true);
        expect(isolate.spawned, true);
        expect(controller.modelLoaded, true);
        expect(controller.segments[0].hasAudio, true);
        expect(controller.segments[0].dbRecordExists, true);

        // Verify stored in DB
        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.audioData, isNotNull);
      });

      test('reuses model for subsequent generations', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );
        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 1,
          config: _qwen3Config(modelDir: '/models'),
        );

        // spawn should only be called once
        expect(isolate.synthesizeRequests, hasLength(2));
      });

      test('uses per-segment ref_wav_path', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/female.wav',
          ),
        );

        expect(isolate.synthesizeRequests.first.$2, '/voices/female.wav');
      });

      test(
        'stores segment metadata refWavPath in DB, not resolved synthesis path',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: '今日は天気です。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          // segment.refWavPath is null (meaning "設定値")
          expect(controller.segments[0].refWavPath, isNull);
          expect(controller.segments[0].dbRecordExists, false);

          // Generate with a resolved full path (as the UI would pass)
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(
              modelDir: '/models',
              refWavPath: '/Users/someone/voices/voice.wav',
            ),
          );

          // DB should store segment.refWavPath (null), NOT the resolved path
          final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
          expect(dbSegment.refWavPath, isNull);
        },
      );

      test(
        'stores explicit segment refWavPath in DB on first insert',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: '今日は天気です。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          // Directly set refWavPath without creating a DB record
          controller.segments[0].refWavPath = 'custom_voice.wav';
          expect(controller.segments[0].dbRecordExists, false);

          // Generate with a resolved full path (insertSegment path)
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(
              modelDir: '/models',
              refWavPath: '/Users/someone/voices/custom_voice.wav',
            ),
          );

          // DB should store the metadata value, not the resolved path
          final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
          expect(dbSegment.refWavPath, 'custom_voice.wav');
        },
      );

      test('stores empty-string refWavPath in DB on first insert', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Set refWavPath to '' (meaning "なし")
        controller.segments[0].refWavPath = '';
        expect(controller.segments[0].dbRecordExists, false);

        // Generate with null (resolved from '' → no reference audio)
        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        // DB should store '' (not null), preserving "なし" setting
        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.refWavPath, '');
      });

      test('updates existing DB record audio on regeneration', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '編集済みテキスト。',
          textOffset: 0,
          textLength: 8,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].dbRecordExists, true);
        expect(controller.segments[0].hasAudio, false);

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(controller.segments[0].hasAudio, true);
        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.audioData, isNotNull);
      });
    });

    group('generateAllUngenerated', () {
      test('generates only segments without audio', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        // Segment 0 already has audio
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '今日は天気です。',
          textOffset: 0,
          textLength: 8,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final progressUpdates = <(int, int)>[];
        controller.onProgress = (current, total) {
          progressUpdates.add((current, total));
        };

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(modelDir: '/models'),
        );

        // Only segment 1 should have been synthesized
        expect(isolate.synthesizeRequests, hasLength(1));
        expect(controller.segments[1].hasAudio, true);
        expect(progressUpdates, [(1, 1)]);
      });

      test('calls onSegmentStart before each segment generation', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '文1。文2。文3。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Mark segment 1 as already having audio
        controller.segments[1].hasAudio = true;

        final startedSegments = <int>[];
        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(modelDir: '/models'),
          onSegmentStart: (index) {
            startedSegments.add(index);
          },
        );

        // Segments 0 and 2 should be generated (1 already has audio)
        expect(startedSegments, [0, 2]);
      });

      test('does nothing when all segments have audio', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'テスト。',
          textOffset: 0,
          textLength: 4,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(isolate.synthesizeRequests, isEmpty);
        expect(isolate.spawned, false);
      });
    });

    group('playSegment', () {
      test('plays a generated segment', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'テスト。',
          textOffset: 0,
          textLength: 4,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.playSegment(0);

        expect(player.currentFilePath, isNotNull);
        expect(player.currentFilePath!, contains('tts_edit_preview_0.wav'));
        // A preview is heard as generated, whatever the read-aloud speed is.
        expect(player.speeds, isEmpty);
      });

      test('does nothing for segment without audio', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.playSegment(0);
        expect(player.currentFilePath, isNull);
      });

      test(
        'stopPlayback is non-terminal — preview still works after stop',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.completed,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'テスト。',
            textOffset: 0,
            textLength: 4,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.playSegment(0);
          expect(player.currentFilePath, isNotNull);

          // User presses stop in the middle of playback…
          player.currentFilePath = null;
          await controller.stopPlayback();

          // …and then presses play on a segment again — must still work.
          await controller.playSegment(0);
          expect(
            player.currentFilePath,
            isNotNull,
            reason: 'stopPlayback must be non-terminal so preview works again',
          );
        },
      );
    });

    group('playAll', () {
      test('plays all segments with audio, skips ungenerated', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'セグメント0。',
          textOffset: 0,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
        // segment 1 has no audio
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 2,
          text: 'セグメント2。',
          textOffset: 14,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'セグメント0。セグメント1。セグメント2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.playAll();

        // Player should have received file paths for segments 0 and 2
        // (we can only verify the last one set)
        expect(player.currentFilePath, contains('tts_edit_preview_2.wav'));
      });
    });

    group('playAll with realistic player', () {
      test(
        'plays all segments when pause is called between segments',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.completed,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'セグメント0。',
            textOffset: 0,
            textLength: 6,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 1,
            text: 'セグメント1。',
            textOffset: 6,
            textLength: 6,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 2,
            text: 'セグメント2。',
            textOffset: 12,
            textLength: 6,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final isolate = FakeTtsIsolate();
          final player = RealisticFakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'セグメント0。セグメント1。セグメント2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.playAll();

          expect(player.playedFiles, hasLength(3));
        },
      );
    });

    group('playAll from a start index', () {
      /// Builds a controller over [count] segments, giving audio to every one
      /// except the indices in [withoutAudio].
      Future<TtsEditController> loadedController({
        required int count,
        required TtsAudioPlayer player,
        Set<int> withoutAudio = const {},
      }) async {
        final texts = List.generate(count, (i) => 'セグメント$i。');
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        for (var i = 0; i < count; i++) {
          if (withoutAudio.contains(i)) continue;
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: i,
            text: texts[i],
            textOffset: i * texts[i].length,
            textLength: texts[i].length,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
        }

        final controller = TtsEditController(
          ttsIsolate: FakeTtsIsolate(),
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );
        await controller.loadSegments(
          text: texts.join(),
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        return controller;
      }

      /// The segment indices behind the preview files the player received.
      List<int> playedIndices(RealisticFakeAudioPlayer player) {
        final pattern = RegExp(r'tts_edit_preview_(\d+)\.wav');
        return player.playedFiles
            .map((path) => int.parse(pattern.firstMatch(path)!.group(1)!))
            .toList();
      }

      test(
        'starts at the given index and leaves earlier segments unplayed',
        () async {
          final player = RealisticFakeAudioPlayer();
          final controller = await loadedController(count: 4, player: player);

          await controller.playAll(startIndex: 2);

          expect(playedIndices(player), [2, 3]);
        },
      );

      test('starts at the first segment when no index is given', () async {
        final player = RealisticFakeAudioPlayer();
        final controller = await loadedController(count: 4, player: player);

        await controller.playAll();

        expect(playedIndices(player), [0, 1, 2, 3]);
      });

      test('skips ungenerated segments at or after the start index', () async {
        final player = RealisticFakeAudioPlayer();
        final controller = await loadedController(
          count: 5,
          player: player,
          withoutAudio: {3},
        );

        await controller.playAll(startIndex: 2);

        expect(playedIndices(player), [2, 4]);
      });

      test(
        'starts at the next generated segment when the start index has none',
        () async {
          final player = RealisticFakeAudioPlayer();
          final controller = await loadedController(
            count: 4,
            player: player,
            withoutAudio: {2},
          );

          await controller.playAll(startIndex: 2);

          expect(playedIndices(player), [3]);
        },
      );

      test('notifies onSegmentStart only for the segments it plays', () async {
        final player = RealisticFakeAudioPlayer();
        final controller = await loadedController(
          count: 5,
          player: player,
          withoutAudio: {3},
        );

        final started = <int>[];
        await controller.playAll(startIndex: 2, onSegmentStart: started.add);

        expect(started, [2, 4]);
      });

      test('returns true when it reaches the end', () async {
        final player = RealisticFakeAudioPlayer();
        final controller = await loadedController(count: 3, player: player);

        expect(await controller.playAll(), true);
      });

      test(
        'returns true when no generated segment remains from the start index',
        () async {
          final player = RealisticFakeAudioPlayer();
          final controller = await loadedController(
            count: 4,
            player: player,
            withoutAudio: {2, 3},
          );

          final reachedEnd = await controller.playAll(startIndex: 2);

          expect(reachedEnd, true);
          expect(playedIndices(player), isEmpty);
        },
      );

      test('treats a negative start index as the first segment', () async {
        // playSegment already ignores out-of-range indices; playAll would
        // instead walk off the front of the list and throw.
        final player = RealisticFakeAudioPlayer();
        final controller = await loadedController(count: 3, player: player);

        final reachedEnd = await controller.playAll(startIndex: -1);

        expect(reachedEnd, true);
        expect(playedIndices(player), [0, 1, 2]);
      });

      test(
        'does not start a segment that was stopped during its read',
        () async {
          // stopPlayback interrupts the player, but in this window the player is
          // not holding anything yet — so without a check the segment starts
          // playing after the UI has already returned to idle.
          final gated = GatedReadRepository(database);
          final player = RealisticFakeAudioPlayer();

          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'セグメント0。',
            textOffset: 0,
            textLength: 7,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final controller = TtsEditController(
            ttsIsolate: FakeTtsIsolate(),
            audioPlayer: player,
            repository: gated,
            tempDirPath: tempDir.path,
          );
          await controller.loadSegments(
            text: 'セグメント0。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          final playing = controller.playAll();
          await gated.reachedRead.future;
          await controller.stopPlayback();
          gated.releaseRead.complete();

          expect(await playing, false);
          expect(player.playedFiles, isEmpty);
        },
      );

      test('returns false when the user stops playback midway', () async {
        final player = NeverCompletingAudioPlayer();
        final controller = await loadedController(count: 3, player: player);

        final playing = controller.playAll();
        // Stop once the first segment is actually playing, not after a fixed
        // number of event-loop turns.
        await player.playStarted.future;
        await controller.stopPlayback();

        expect(await playing, false);
      });
    });

    group('updateSegmentText', () {
      test('creates DB record and clears audio for new segment', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '山奥の一軒家',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].dbRecordExists, false);

        await controller.updateSegmentText(0, '山奥のいっけんや');

        expect(controller.segments[0].text, '山奥のいっけんや');
        expect(controller.segments[0].hasAudio, false);
        expect(controller.segments[0].dbRecordExists, true);

        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.text, '山奥のいっけんや');
        expect(dbSegment.audioData, isNull);
      });

      test('updates existing DB record and deletes audio', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '原文テキスト。',
          textOffset: 0,
          textLength: 7,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '原文テキスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].hasAudio, true);

        await controller.updateSegmentText(0, '編集済み。');

        expect(controller.segments[0].text, '編集済み。');
        expect(controller.segments[0].hasAudio, false);

        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.text, '編集済み。');
        expect(dbSegment.audioData, isNull);
      });
    });

    group('updateSegmentRefWavPath', () {
      test('updates ref_wav_path in DB', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'テスト。',
          textOffset: 0,
          textLength: 4,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.updateSegmentRefWavPath(0, '/voices/male.wav');

        expect(controller.segments[0].refWavPath, '/voices/male.wav');
        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.refWavPath, '/voices/male.wav');
      });
    });

    group('updateSegmentMemo', () {
      test('updates memo in DB', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'テスト。',
          textOffset: 0,
          textLength: 4,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.updateSegmentMemo(0, '感情的に読む');

        expect(controller.segments[0].memo, '感情的に読む');
        final dbSegment = await repository.getSegmentByIndex(episodeId, 0);
        expect(dbSegment.memo, '感情的に読む');
      });
    });

    group('irodori memo -> caption propagation', () {
      test(
        'irodori: segment memo is passed as caption on regenerate',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 48000,
            status: TtsEpisodeStatus.partial,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'テスト。',
            textOffset: 0,
            textLength: 4,
          );
          await repository.updateSegmentMemo(episodeId, 0, '怒って叫んでいる');

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 48000,
          );

          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _irodoriConfig(),
          );

          expect(isolate.synthesizeCaptions.single, '怒って叫んでいる');
        },
      );

      test('irodori: empty memo yields no caption', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 48000,
        );
        await controller.updateSegmentMemo(0, '');

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _irodoriConfig(),
        );

        expect(isolate.synthesizeCaptions.single, isNull);
      });

      test('qwen3: segment memo is NOT passed as caption', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        await controller.updateSegmentMemo(0, '怒って叫んでいる');

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );

        expect(isolate.synthesizeCaptions.single, isNull);
      });

      test(
        'irodori: generateAllUngenerated passes each memo as caption',
        () async {
          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: '一文目。二文目。',
            fileName: 'test.txt',
            sampleRate: 48000,
          );
          await controller.updateSegmentMemo(0, 'ささやくように');
          await controller.updateSegmentMemo(1, '');

          await controller.generateAllUngenerated(
            config: _irodoriConfig(),
            resolveRefWavPath: null,
          );

          expect(isolate.synthesizeCaptions, hasLength(2));
          expect(isolate.synthesizeCaptions[0], 'ささやくように');
          expect(isolate.synthesizeCaptions[1], isNull);
        },
      );
    });

    group('resetSegment', () {
      test('restores original text and deletes DB record', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '山奥のいっけんや',
          textOffset: 0,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
          refWavPath: '/voice.wav',
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '山奥の一軒家',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].text, '山奥のいっけんや');
        expect(controller.segments[0].hasAudio, true);

        await controller.resetSegment(0);

        expect(controller.segments[0].text, '山奥の一軒家');
        expect(controller.segments[0].hasAudio, false);
        expect(controller.segments[0].refWavPath, isNull);
        expect(controller.segments[0].dbRecordExists, false);

        // Verify DB record is deleted
        final count = await repository.getSegmentCount(episodeId);
        expect(count, 0);
      });

      test('resets an unedited segment with no DB record', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '山奥の一軒家',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].dbRecordExists, false);
        expect(controller.segments[0].text, '山奥の一軒家');

        // Reset should be a no-op but not throw
        await controller.resetSegment(0);

        expect(controller.segments[0].text, '山奥の一軒家');
        expect(controller.segments[0].hasAudio, false);
        expect(controller.segments[0].refWavPath, isNull);
        expect(controller.segments[0].memo, isNull);
        expect(controller.segments[0].dbRecordExists, false);
      });
    });

    group('generateAllUngenerated with empty ref_wav_path', () {
      test('treats empty ref_wav_path as no reference audio', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Set segment 0 ref_wav_path to empty string ("なし")
        controller.segments[0].refWavPath = '';

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/global.wav',
          ),
        );

        expect(isolate.synthesizeRequests, hasLength(2));
        // Segment 0: empty ref should be treated as null
        expect(isolate.synthesizeRequests[0].$2, isNull);
        // Segment 1: null ref should fall back to global
        expect(isolate.synthesizeRequests[1].$2, '/voices/global.wav');
      });
    });

    group('generateAllUngenerated with resolveRefWavPath callback', () {
      test('resolves per-segment refWavPath via callback', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Set segment 0 to a specific reference audio filename
        controller.segments[0].refWavPath = 'custom_voice.wav';

        await controller.generateAllUngenerated(
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/global.wav',
          ),
          resolveRefWavPath: (fileName) => '/voices/$fileName',
        );

        expect(isolate.synthesizeRequests, hasLength(2));
        // Segment 0: per-segment ref resolved via callback
        expect(isolate.synthesizeRequests[0].$2, '/voices/custom_voice.wav');
        // Segment 1: null ref falls back to global
        expect(isolate.synthesizeRequests[1].$2, '/voices/global.wav');
      });

      test('passes filename as-is when resolveRefWavPath is null', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        controller.segments[0].refWavPath = 'custom_voice.wav';

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/global.wav',
          ),
        );

        expect(isolate.synthesizeRequests, hasLength(2));
        // Segment 0: filename passed as-is (backward compatibility)
        expect(isolate.synthesizeRequests[0].$2, 'custom_voice.wav');
        // Segment 1: null ref falls back to global
        expect(isolate.synthesizeRequests[1].$2, '/voices/global.wav');
      });

      test('treats empty refWavPath as null even with callback', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        controller.segments[0].refWavPath = '';

        await controller.generateAllUngenerated(
          config: _qwen3Config(
            modelDir: '/models',
            refWavPath: '/voices/global.wav',
          ),
          resolveRefWavPath: (fileName) => '/voices/$fileName',
        );

        expect(isolate.synthesizeRequests, hasLength(2));
        // Segment 0: empty string treated as null (no reference audio)
        expect(isolate.synthesizeRequests[0].$2, isNull);
        // Segment 1: null ref falls back to global
        expect(isolate.synthesizeRequests[1].$2, '/voices/global.wav');
      });
    });

    group('resetAll', () {
      test('resets all segments to original state', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '編集済み0。',
          textOffset: 0,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '編集済み1。',
          textOffset: 7,
          textLength: 6,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'オリジナル0。オリジナル1。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.resetAll();

        expect(controller.segments[0].text, 'オリジナル0。');
        expect(controller.segments[0].hasAudio, false);
        expect(controller.segments[0].dbRecordExists, false);
        expect(controller.segments[1].text, 'オリジナル1。');
        expect(controller.segments[1].dbRecordExists, false);

        final count = await repository.getSegmentCount(episodeId);
        expect(count, 0);
      });

      test('deletes episode record when all segments are reset', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'セグメント0。',
          textOffset: 0,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: 'セグメント1。',
          textOffset: 7,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'セグメント0。セグメント1。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.resetAll();

        // Episode record should be deleted when no segments remain
        final episode = await repository.findEpisodeByFileName('test.txt');
        expect(episode, isNull);
      });
    });

    group('resetSegment episode status update', () {
      test('deletes episode when last audio segment is reset', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: 'セグメント0。',
          textOffset: 0,
          textLength: 6,
          audioData: _makeWavBytes(),
          sampleCount: 5,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'セグメント0。セグメント1。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.resetSegment(0);

        // Episode record should be deleted when no segments remain
        final episode = await repository.findEpisodeByFileName('test.txt');
        expect(episode, isNull);
      });

      test(
        'keeps episode with partial status when some segments remain',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.completed,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'セグメント0。',
            textOffset: 0,
            textLength: 6,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 1,
            text: 'セグメント1。',
            textOffset: 7,
            textLength: 6,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'セグメント0。セグメント1。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.resetSegment(0);

          // Episode should remain with partial status
          final episode = await repository.findEpisodeByFileName('test.txt');
          expect(episode, isNotNull);
          expect(episode!.status, TtsEpisodeStatus.partial);
        },
      );
    });

    group('cancel', () {
      test('cancel disposes TtsIsolate when model is loaded', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Load model by generating
        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(controller.modelLoaded, true);
        expect(isolate.disposed, false);

        await controller.cancel();

        expect(isolate.aborted, true);
        expect(isolate.disposed, true);
        expect(controller.modelLoaded, false);
      });

      test('can generate again after cancel', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate1 = FakeTtsIsolate();
        final isolate2 = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate1,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
          ttsIsolateFactory: () => isolate2,
        );

        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        await controller.cancel();
        expect(isolate1.disposed, true);
        expect(controller.modelLoaded, false);

        // Generate again after cancel - should use new isolate
        final result = await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 1,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(result, true);
        expect(isolate2.spawned, true);
        expect(controller.segments[1].hasAudio, true);
      });

      test('cancel is safe when model not loaded', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // cancel without ever loading model
        await controller.cancel();

        expect(isolate.disposed, false);
      });
    });

    group('cancel during model load', () {
      test('cancel during model load does not hang', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        // Create isolate that never responds to loadModel
        final isolate = FakeTtsIsolate();
        isolate.blockModelLoad = true;
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Start generation - will block on model loading
        var generateCompleted = false;
        final generateFuture = controller
            .generateSegment(
              resolveRefWavPath: null,
              segmentIndex: 0,
              config: _qwen3Config(modelDir: '/models'),
            )
            .then((result) {
              generateCompleted = true;
              return result;
            });

        // Let event loop process until spawn is called
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        expect(isolate.spawned, true);
        expect(generateCompleted, false);

        // Cancel while model is loading
        await controller.cancel();

        // generateSegment should now complete (return false)
        final result = await generateFuture;
        expect(generateCompleted, true);
        expect(result, false);
      });

      test(
        'cancel disposes spawned isolate even when model not loaded',
        () async {
          await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );

          final isolate = FakeTtsIsolate();
          isolate.blockModelLoad = true;
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          // Start generation to trigger spawn
          unawaited(
            controller.generateSegment(
              resolveRefWavPath: null,
              segmentIndex: 0,
              config: _qwen3Config(modelDir: '/models'),
            ),
          );
          await Future.delayed(Duration.zero);
          await Future.delayed(Duration.zero);
          expect(isolate.spawned, true);
          expect(controller.modelLoaded, false);

          // Cancel should dispose the spawned but not-loaded isolate
          await controller.cancel();

          expect(isolate.disposed, true);
        },
      );
    });

    group('cancel during synthesis', () {
      test(
        'cancel during _synthesize resolves generateAllUngenerated immediately',
        () async {
          await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );

          final isolate = FakeTtsIsolate();
          isolate.synthesizeGate = Completer<void>();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: '文1。文2。文3。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          // Start generateAllUngenerated - will block on first synthesize
          var generateCompleted = false;
          final generateFuture = controller
              .generateAllUngenerated(
                resolveRefWavPath: null,
                config: _qwen3Config(modelDir: '/models'),
              )
              .then((_) {
                generateCompleted = true;
              });

          // Let the event loop process until synthesize is called
          await Future.delayed(Duration.zero);
          await Future.delayed(Duration.zero);
          expect(isolate.synthesizeRequests, hasLength(1));
          expect(generateCompleted, false);

          // Cancel while synthesize is pending
          await controller.cancel();

          // generateAllUngenerated should now complete
          await generateFuture;
          expect(generateCompleted, true);

          // Only first segment was attempted, none completed
          expect(controller.segments[0].hasAudio, false);
          expect(controller.segments[1].hasAudio, false);
          expect(controller.segments[2].hasAudio, false);
        },
      );
    });

    group('episode sample rate', () {
      test(
        'episode is created with the sample rate passed to loadSegments',
        () async {
          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          // Simulate the Piper engine (22050 Hz) being active: the dialog
          // resolves config.sampleRate and passes it to loadSegments.
          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 22050,
          );

          // Trigger episode creation via a segment operation.
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(sampleRate: 22050),
          );

          final episode = await repository.findEpisodeByFileName('test.txt');
          expect(episode, isNotNull);
          expect(
            episode!.sampleRate,
            22050,
            reason:
                'episode sample_rate must reflect the value passed to '
                'loadSegments (the active engine), not a hard-coded 24000',
          );
        },
      );
    });

    group('dispose', () {
      test(
        'disposes the SegmentPlayer (and underlying audio player) on dispose',
        () async {
          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.dispose();

          expect(
            player.isDisposed,
            true,
            reason:
                'dispose() must dispose the SegmentPlayer so the platform '
                'audio player is released and does not leak',
          );
        },
      );

      test(
        'disposes SegmentPlayer before deleting temporary preview files',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.completed,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'テスト。',
            textOffset: 0,
            textLength: 4,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final previewPath = '${tempDir.path}/tts_edit_preview_0.wav';
          final spyPlayer = _OrderSpySegmentPlayer(
            player: player,
            previewPath: previewPath,
          );
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            segmentPlayer: spyPlayer,
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.playSegment(0);
          expect(
            File(previewPath).existsSync(),
            true,
            reason: 'sanity: preview file should be written by playSegment',
          );

          await controller.dispose();

          expect(
            spyPlayer.previewExistedAtDispose,
            true,
            reason:
                'SegmentPlayer must be disposed before temporary preview '
                'files are deleted (Windows file-lock safety)',
          );
          expect(
            File(previewPath).existsSync(),
            false,
            reason: 'preview files must be cleaned up after dispose',
          );
        },
      );

      test(
        'cleans up temporary files even if SegmentPlayer.dispose throws',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.completed,
          );
          await repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: 0,
            text: 'テスト。',
            textOffset: 0,
            textLength: 4,
            audioData: _makeWavBytes(),
            sampleCount: 5,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final previewPath = '${tempDir.path}/tts_edit_preview_0.wav';
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
            segmentPlayer: _ThrowingSegmentPlayer(player: player),
          );

          await controller.loadSegments(
            text: 'テスト。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.playSegment(0);
          expect(File(previewPath).existsSync(), true);

          await expectLater(controller.dispose(), throwsA(isA<StateError>()));

          expect(
            File(previewPath).existsSync(),
            false,
            reason:
                'temp files must be cleaned up even when player dispose '
                'throws (cleanup runs in finally)',
          );
        },
      );

      test('disposes TtsIsolate if model was loaded', () async {
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/models'),
        );

        await controller.dispose();

        expect(isolate.disposed, true);
      });

      test('does not dispose TtsIsolate if model was never loaded', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: 'テスト。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.dispose();

        expect(isolate.disposed, false);
      });
    });

    group('text hash storage', () {
      test(
        'stores text_hash when episode is created via segment operation',
        () async {
          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          const text = '今日は天気です。散歩に出かけよう。';
          final expectedHash = sha256.convert(utf8.encode(text)).toString();

          await controller.loadSegments(
            text: text,
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          // Trigger episode creation via segment ref_wav_path update
          await controller.updateSegmentRefWavPath(0, 'voice.wav');

          final episode = await repository.findEpisodeByFileName('test.txt');
          expect(episode, isNotNull);
          expect(episode!.textHash, expectedHash);

          await controller.dispose();
        },
      );

      test(
        'updates text_hash when existing episode has null text_hash',
        () async {
          // Create episode without text_hash (simulating pre-fix state)
          await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );

          final isolate = FakeTtsIsolate();
          final player = FakeAudioPlayer();
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: player,
            repository: repository,
            tempDirPath: tempDir.path,
          );

          const text = '今日は天気です。散歩に出かけよう。';
          final expectedHash = sha256.convert(utf8.encode(text)).toString();

          await controller.loadSegments(
            text: text,
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          final episode = await repository.findEpisodeByFileName('test.txt');
          expect(episode, isNotNull);
          expect(episode!.textHash, expectedHash);

          await controller.dispose();
        },
      );

      test('preserves existing non-null text_hash on loadSegments', () async {
        const existingHash = 'existing_hash_value';
        await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
          textHash: existingHash,
        );

        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        await controller.loadSegments(
          text: '今日は天気です。散歩に出かけよう。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final episode = await repository.findEpisodeByFileName('test.txt');
        expect(episode, isNotNull);
        expect(episode!.textHash, existingHash);

        await controller.dispose();
      });

      test('edit-created episode is reused by streaming controller '
          'with matching text', () async {
        final isolate = FakeTtsIsolate();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        const text = '今日は天気です。散歩に出かけよう。';

        await controller.loadSegments(
          text: text,
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Generate a segment to trigger episode creation with audio
        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(modelDir: '/model'),
        );

        await controller.dispose();

        // Verify episode exists with correct text_hash
        final episode = await repository.findEpisodeByFileName('test.txt');
        expect(episode, isNotNull);

        final textHash = sha256.convert(utf8.encode(text)).toString();
        final storedHash = episode!.textHash;
        expect(storedHash, textHash);

        // Verify the streaming controller would reuse it (hash matches)
        final episodeId = episode.id;
        final segments = await repository.getSegments(episodeId);
        expect(segments, hasLength(1));
        expect(segments[0].audioData, isNotNull);
      });
    });

    group('synthesis failure reporting', () {
      Future<String?> captureFailureReason({String? nativeError}) async {
        final isolate = FakeTtsIsolate();
        isolate.synthesizeGate = Completer<void>();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        String? captured;
        var called = false;
        controller.onSynthesisFailed = (reason) {
          captured = reason;
          called = true;
        };

        await controller.loadSegments(
          text: 'エルリックは勇者だ。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final generateFuture = controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );

        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        isolate.failSynthesis(error: nativeError);
        await generateFuture;

        expect(called, isTrue, reason: 'the failure must be reported');
        return captured;
      }

      test('reports the native cause held by the session', () async {
        final reason = await captureFailureReason(
          nativeError:
              'unsupported WAV encoding '
              '(need PCM16, PCM24, or float32)',
        );

        expect(reason, contains('unsupported WAV encoding'));
      });

      test(
        'reports a null cause when the failure carried no message',
        () async {
          expect(await captureFailureReason(), isNull);
        },
      );

      test('a failed model load is reported with its reason', () async {
        final isolate = FakeTtsIsolate(
          modelLoadSuccess: false,
          modelLoadError:
              'Piper native library piper_plus.framework is not in this build',
        );
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
        );
        String? captured;
        var called = false;
        controller.onSynthesisFailed = (reason) {
          captured = reason;
          called = true;
        };
        await controller.loadSegments(
          text: 'エルリックは勇者だ。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final ok = await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );

        expect(ok, isFalse);
        expect(called, isTrue, reason: 'a load failure must not be silent');
        expect(captured, contains('piper_plus.framework'));
      });

      test(
        'a stop earlier in the dialog does not silence a later failure',
        () async {
          // stopPlayback() and cancel() end the work in flight; a generation the
          // user starts afterwards is a fresh request and must still report.
          final isolate = FakeTtsIsolate(
            modelLoadSuccess: false,
            modelLoadError: 'Piper native library is not in this build',
          );
          final controller = TtsEditController(
            ttsIsolate: isolate,
            audioPlayer: FakeAudioPlayer(),
            repository: repository,
            tempDirPath: tempDir.path,
          );
          String? captured;
          controller.onSynthesisFailed = (reason) => captured = reason;
          await controller.loadSegments(
            text: 'エルリックは勇者だ。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.stopPlayback();
          await controller.generateSegment(
            resolveRefWavPath: null,
            segmentIndex: 0,
            config: _qwen3Config(),
          );

          expect(captured, contains('not in this build'));
        },
      );

      test('a user cancel is not reported as a synthesis failure', () async {
        final isolate = FakeTtsIsolate();
        isolate.synthesizeGate = Completer<void>();
        final player = FakeAudioPlayer();
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: player,
          repository: repository,
          tempDirPath: tempDir.path,
        );

        var reported = false;
        controller.onSynthesisFailed = (_) => reported = true;

        await controller.loadSegments(
          text: 'エルリックは勇者だ。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        final generateFuture = controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);

        await controller.cancel();
        await generateFuture;

        expect(
          reported,
          isFalse,
          reason: 'a deliberate cancel must not surface a failure toast',
        );
      });
    });

    group('segment skip', () {
      TtsEditController buildController(
        FakeTtsIsolate isolate,
        FakeAudioPlayer player, {
        TtsDictionaryRepository? dict,
      }) => TtsEditController(
        ttsIsolate: isolate,
        audioPlayer: player,
        repository: repository,
        tempDirPath: tempDir.path,
        dictionaryRepository: dict,
      );

      test('persists the skip flag for a segment with no DB record', () async {
        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.setSegmentSkip(1, true);

        expect(controller.segments[1].skip, isTrue);
        final episode = await repository.findEpisodeByFileName('test.txt');
        final stored = await repository.getSegmentByIndex(episode!.id, 1);
        expect(stored.skip, isTrue);
        expect(stored.audioData, isNull);
      });

      test('keeps generated audio when a segment is skipped', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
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

        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.setSegmentSkip(0, true);

        // A misclick must not destroy minutes of synthesis.
        final stored = await repository.getSegmentByIndex(episodeId, 0);
        expect(stored.skip, isTrue);
        expect(stored.audioData, isNotNull);
        expect(controller.segments[0].hasAudio, isTrue);
      });

      test('un-skipping restores the segment', () async {
        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.setSegmentSkip(1, true);
        await controller.setSegmentSkip(1, false);

        expect(controller.segments[1].skip, isFalse);
        final episode = await repository.findEpisodeByFileName('test.txt');
        final stored = await repository.getSegmentByIndex(episode!.id, 1);
        expect(stored.skip, isFalse);
      });

      test('loadSegments reflects the stored skip flag', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 1,
          text: '文2。',
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        expect(controller.segments[0].skip, isFalse);
        expect(controller.segments[1].skip, isTrue);
      });

      test(
        'skipping the last ungenerated segment completes the episode',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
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

          final controller = buildController(
            FakeTtsIsolate(),
            FakeAudioPlayer(),
          );
          await controller.loadSegments(
            text: '文1。文2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.setSegmentSkip(1, true);

          // Without this the file browser's completion mark would never
          // appear for an episode the user has finished with.
          final episode = await repository.findEpisodeByFileName('test.txt');
          expect(episode!.status, TtsEpisodeStatus.completed);
        },
      );

      test('un-skipping drops a completed episode back to partial', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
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
          textOffset: 4,
          textLength: 3,
          skip: true,
        );

        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.setSegmentSkip(1, false);

        final episode = await repository.findEpisodeByFileName('test.txt');
        expect(episode!.status, TtsEpisodeStatus.partial);
      });

      test(
        'generateAllUngenerated does not generate skipped segments',
        () async {
          final isolate = FakeTtsIsolate();
          final controller = buildController(isolate, FakeAudioPlayer());
          await controller.loadSegments(
            text: '文1。文2。文3。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );
          await controller.setSegmentSkip(1, true);

          await controller.generateAllUngenerated(
            resolveRefWavPath: null,
            config: _qwen3Config(modelDir: '/models'),
          );

          expect(isolate.synthesizeRequests.map((r) => r.$1), ['文1。', '文3。']);
          expect(controller.segments[1].hasAudio, isFalse);
        },
      );

      test(
        'generateAllUngenerated does nothing when every gap is skipped',
        () async {
          final isolate = FakeTtsIsolate();
          final controller = buildController(isolate, FakeAudioPlayer());
          await controller.loadSegments(
            text: '文1。文2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );
          await controller.setSegmentSkip(0, true);
          await controller.setSegmentSkip(1, true);

          await controller.generateAllUngenerated(
            resolveRefWavPath: null,
            config: _qwen3Config(modelDir: '/models'),
          );

          expect(isolate.synthesizeRequests, isEmpty);
          expect(
            controller.modelLoaded,
            isFalse,
            reason: 'no work means the model must not be loaded',
          );
        },
      );

      test(
        'playAll does not play a skipped segment that holds audio',
        () async {
          final episodeId = await repository.createEpisode(
            fileName: 'test.txt',
            sampleRate: 24000,
            status: TtsEpisodeStatus.partial,
          );
          for (var i = 0; i < 3; i++) {
            await repository.insertSegment(
              episodeId: episodeId,
              segmentIndex: i,
              text: '文$i。',
              textOffset: i * 4,
              textLength: 3,
              audioData: _makeWavBytes(),
              sampleCount: 5,
              skip: i == 1,
            );
          }

          final controller = buildController(
            FakeTtsIsolate(),
            FakeAudioPlayer(),
          );
          await controller.loadSegments(
            text: '文0。文1。文2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          final played = <int>[];
          await controller.playAll(onSegmentStart: played.add);

          // Audio presence cannot stand in for the skip decision.
          expect(played, [0, 2]);
        },
      );

      test('playSegment refuses a skipped segment that holds audio', () async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.partial,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文1。',
          textOffset: 0,
          textLength: 3,
          audioData: _makeWavBytes(),
          sampleCount: 5,
          skip: true,
        );

        final player = FakeAudioPlayer();
        final controller = buildController(FakeTtsIsolate(), player);
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.playSegment(0);

        // The dialog disables the button for skipped rows, but the guard
        // belongs at the controller boundary too: audio presence is not the
        // skip decision anywhere.
        expect(player.currentFilePath, isNull);
      });

      test('resetSegment clears the skip flag', () async {
        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        await controller.setSegmentSkip(1, true);

        await controller.resetSegment(1);

        expect(controller.segments[1].skip, isFalse);
      });

      test('resetAll clears every skip flag', () async {
        final controller = buildController(FakeTtsIsolate(), FakeAudioPlayer());
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        await controller.setSegmentSkip(0, true);
        await controller.setSegmentSkip(1, true);

        await controller.resetAll();

        expect(controller.segments.every((s) => !s.skip), isTrue);
      });
    });

    group('blank synthesis input', () {
      TtsEditController buildController(
        FakeTtsIsolate isolate, {
        TtsDictionaryRepository? dict,
      }) => TtsEditController(
        ttsIsolate: isolate,
        audioPlayer: FakeAudioPlayer(),
        repository: repository,
        tempDirPath: tempDir.path,
        dictionaryRepository: dict,
      );

      test(
        'a dictionary-emptied segment is skipped, not synthesized',
        () async {
          await dictRepository.addEntry('――‐', '');

          final isolate = FakeTtsIsolate();
          final controller = buildController(isolate, dict: dictRepository);
          await controller.loadSegments(
            text: '――‐\n文2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.generateAllUngenerated(
            resolveRefWavPath: null,
            config: _qwen3Config(modelDir: '/models'),
          );

          // The blank segment must not reach the engine, and — critically —
          // must not abort the run for everything after it.
          expect(isolate.synthesizeRequests.map((r) => r.$1), ['文2。']);
          expect(controller.segments[0].skip, isTrue);
          expect(controller.segments[1].hasAudio, isTrue);
        },
      );

      test('records the blank segment as skipped in the database', () async {
        await dictRepository.addEntry('――‐', '');

        final controller = buildController(
          FakeTtsIsolate(),
          dict: dictRepository,
        );
        await controller.loadSegments(
          text: '――‐\n文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(modelDir: '/models'),
        );

        final episode = await repository.findEpisodeByFileName('test.txt');
        final stored = await repository.getSegmentByIndex(episode!.id, 0);
        expect(stored.skip, isTrue);
        expect(stored.audioData, isNull);
      });

      test('a whitespace-only segment is skipped too', () async {
        final isolate = FakeTtsIsolate();
        final controller = buildController(isolate);
        await controller.loadSegments(
          text: '文1。文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        await controller.updateSegmentText(0, '   ');

        final generated = await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 0,
          config: _qwen3Config(),
        );

        expect(generated, isTrue);
        expect(isolate.synthesizeRequests, isEmpty);
        expect(controller.segments[0].skip, isTrue);
      });

      test('a blank segment does not report a synthesis failure', () async {
        await dictRepository.addEntry('――‐', '');

        final controller = buildController(
          FakeTtsIsolate(),
          dict: dictRepository,
        );
        var reported = false;
        controller.onSynthesisFailed = (_) => reported = true;

        await controller.loadSegments(
          text: '――‐\n文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(modelDir: '/models'),
        );

        expect(reported, isFalse);
      });

      test(
        'a reset dictionary-emptied segment becomes skipped again',
        () async {
          await dictRepository.addEntry('――‐', '');

          final isolate = FakeTtsIsolate();
          final controller = buildController(isolate, dict: dictRepository);
          await controller.loadSegments(
            text: '――‐\n文2。',
            fileName: 'test.txt',
            sampleRate: 24000,
          );

          await controller.generateAllUngenerated(
            resolveRefWavPath: null,
            config: _qwen3Config(modelDir: '/models'),
          );
          expect(controller.segments[0].skip, isTrue);

          await controller.resetSegment(0);
          expect(
            controller.segments[0].skip,
            isFalse,
            reason: 'reset returns the segment to a generation candidate',
          );

          await controller.generateAllUngenerated(
            resolveRefWavPath: null,
            config: _qwen3Config(modelDir: '/models'),
          );

          // Reset restores the dictionary-converted text, which is empty
          // again — so the cycle is self-consistent rather than oscillating.
          expect(controller.segments[0].skip, isTrue);
          expect(
            isolate.synthesizeRequests.map((r) => r.$1),
            isNot(contains('――‐')),
          );
        },
      );

      test('loadSegments alone writes nothing to the database', () async {
        await dictRepository.addEntry('――‐', '');

        final controller = buildController(
          FakeTtsIsolate(),
          dict: dictRepository,
        );
        await controller.loadSegments(
          text: '――‐\n文2。',
          fileName: 'test.txt',
          sampleRate: 24000,
        );

        // Opening the dialog is a read: it must not create an episode row
        // and light up the file browser's badge.
        expect(await repository.findEpisodeByFileName('test.txt'), isNull);
      });
    });

    test('a cancelled run ends once its worker has exited', () async {
      final exit = Completer<void>();
      final worker = ScriptedTtsIsolate(pending: {'文1。'}, exit: exit.future);
      final controller = TtsEditController(
        ttsIsolate: worker,
        audioPlayer: FakeAudioPlayer(),
        repository: repository,
        tempDirPath: tempDir.path,
        ttsIsolateFactory: FakeTtsIsolate.new,
      );
      addTearDown(controller.dispose);
      await controller.loadSegments(
        text: '文1。文2。',
        fileName: 'test.txt',
        sampleRate: 24000,
      );
      var ended = false;
      final running = controller
          .generateAllUngenerated(
            config: _qwen3Config(modelDir: '/models'),
            resolveRefWavPath: null,
          )
          .then((_) => ended = true);
      await _waitUntil(() => worker.spoken.isNotEmpty);

      final cancelling = controller.cancel();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // The screen offers the next run when this one ends: before the exit
      // its model would load beside the old one.
      expect(ended, isFalse);

      exit.complete();
      await cancelling;
      await running;
    });

    group('episode status after generation and edits', () {
      Future<TtsEditController> load(
        FakeTtsIsolate isolate, {
        String text = '文1。文2。文3。',
      }) async {
        final controller = TtsEditController(
          ttsIsolate: isolate,
          audioPlayer: FakeAudioPlayer(),
          repository: repository,
          tempDirPath: tempDir.path,
          ttsIsolateFactory: FakeTtsIsolate.new,
        );
        addTearDown(controller.dispose);
        await controller.loadSegments(
          text: text,
          fileName: 'test.txt',
          sampleRate: 24000,
        );
        return controller;
      }

      Future<void> storeEpisode({
        required TtsEpisodeStatus status,
        required int withAudio,
      }) async {
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: status,
        );
        for (var i = 0; i < withAudio; i++) {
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

      Future<TtsEpisodeStatus?> storedStatus() async =>
          (await repository.findEpisodeByFileName('test.txt'))?.status;

      /// Answers the first synthesis and leaves the second one pending.
      Future<void> finishFirstSentence(FakeTtsIsolate isolate) async {
        await _waitUntil(() => isolate.synthesizeRequests.length == 1);
        isolate.completeSynthesis();
        await _waitUntil(() => isolate.synthesizeRequests.length == 2);
      }

      test('generating every sentence completes the episode', () async {
        final controller = await load(FakeTtsIsolate());

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(),
        );

        expect(await storedStatus(), TtsEpisodeStatus.completed);
      });

      test('a cancelled bulk run leaves a completed mark off', () async {
        // The stale mark is what an edit left behind before this fix.
        await storeEpisode(status: TtsEpisodeStatus.completed, withAudio: 0);
        final isolate = FakeTtsIsolate()..synthesizeGate = Completer<void>();
        final controller = await load(isolate);

        final run = controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(),
        );
        await finishFirstSentence(isolate);
        await controller.cancel();
        await run;

        expect(await storedStatus(), TtsEpisodeStatus.partial);
      });

      test('a failed bulk run leaves a completed mark off', () async {
        await storeEpisode(status: TtsEpisodeStatus.completed, withAudio: 0);
        final isolate = FakeTtsIsolate()..synthesizeGate = Completer<void>();
        final controller = await load(isolate);

        final run = controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(),
        );
        await finishFirstSentence(isolate);
        isolate.failSynthesis(error: 'boom');
        await run;

        expect(await storedStatus(), TtsEpisodeStatus.partial);
      });

      test('a bulk run with nothing to do corrects a stale mark', () async {
        await storeEpisode(status: TtsEpisodeStatus.partial, withAudio: 3);
        final isolate = FakeTtsIsolate();
        final controller = await load(isolate);

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(),
        );

        expect(isolate.synthesizeRequests, isEmpty);
        expect(await storedStatus(), TtsEpisodeStatus.completed);
      });

      test('generating the last missing sentence completes it', () async {
        await storeEpisode(status: TtsEpisodeStatus.partial, withAudio: 2);
        final controller = await load(FakeTtsIsolate());

        await controller.generateSegment(
          resolveRefWavPath: null,
          segmentIndex: 2,
          config: _qwen3Config(),
        );

        expect(await storedStatus(), TtsEpisodeStatus.completed);
      });

      test('editing a sentence of a completed episode reopens it', () async {
        await storeEpisode(status: TtsEpisodeStatus.completed, withAudio: 3);
        final controller = await load(FakeTtsIsolate());

        await controller.updateSegmentText(1, '直した文。');

        expect(await storedStatus(), TtsEpisodeStatus.partial);
      });

      test('a failure before anything is stored creates no episode', () async {
        final controller = await load(FakeTtsIsolate(modelLoadSuccess: false));

        await controller.generateAllUngenerated(
          resolveRefWavPath: null,
          config: _qwen3Config(),
        );

        expect(await storedStatus(), isNull);
      });
    });
  });
}
