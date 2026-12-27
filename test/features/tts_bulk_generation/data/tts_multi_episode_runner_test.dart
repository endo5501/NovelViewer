import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/synthesis_foreground_gate.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_session.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/sleep_inhibitor.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/tts_multi_episode_runner.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tts/support/scripted_tts_isolate.dart';

const _config = IrodoriEngineConfig(
  modelDir: '/fake/model',
  sampleRate: 24000,
  variant: IrodoriModelVariant.v3,
  speakerGuidanceScale: 5.0,
  captionGuidanceScale: 3.0,
  numInferenceSteps: 40,
);

class _RecordingInhibitor implements SleepInhibitor {
  final calls = <String>[];

  @override
  Future<void> acquire() async => calls.add('acquire');

  @override
  Future<void> release() async => calls.add('release');
}

/// A repository whose disk fills up at the given sentence.
class _FullDiskRepository extends TtsAudioRepository {
  _FullDiskRepository(super.database, {required this.failAt});

  final String failAt;

  @override
  Future<void> insertSegment({
    required int episodeId,
    required int segmentIndex,
    required String text,
    required int textOffset,
    required int textLength,
    Uint8List? audioData,
    int? sampleCount,
    String? refWavPath,
    bool skip = false,
  }) {
    if (text == failAt) throw StateError('database or disk is full');
    return super.insertSegment(
      episodeId: episodeId,
      segmentIndex: segmentIndex,
      text: text,
      textOffset: textOffset,
      textLength: textLength,
      audioData: audioData,
      sampleCount: sampleCount,
      refWavPath: refWavPath,
      skip: skip,
    );
  }
}

void main() {
  late Directory folder;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;
  late _RecordingInhibitor inhibitor;
  late List<BulkProgress> progress;
  late List<String> finished;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    folder = Directory.systemTemp.createTempSync('bulk_runner_');
    database = TtsAudioDatabase(folder.path);
    repository = TtsAudioRepository(database);
    inhibitor = _RecordingInhibitor();
    progress = [];
    finished = [];
  });

  tearDown(() async {
    await database.close();
    folder.deleteSync(recursive: true);
  });

  /// Writes an episode of two sentences, "[name]一。" and "[name]二。".
  BulkTarget episode(String name, {bool rebuild = false}) {
    final path = p.join(folder.path, '$name.txt');
    File(path).writeAsStringSync('$name一。$name二。');
    return BulkTarget(fileName: '$name.txt', path: path, rebuild: rebuild);
  }

  /// Takes a worker for each session from [workers], in order.
  TtsMultiEpisodeRunner runnerWith(
    List<ScriptedTtsIsolate> workers, {
    TtsAudioRepository? store,
    SynthesisForegroundGate gate = const AlwaysForegroundGate(),
  }) {
    var next = 0;
    return TtsMultiEpisodeRunner(
      repository: store ?? repository,
      segmenter: const TextSegmenter(),
      sessionFactory: () => TtsSession(isolate: workers[next++]),
      foregroundGate: gate,
      sleepInhibitor: inhibitor,
    );
  }

  Future<BulkOutcome> run(
    TtsMultiEpisodeRunner runner,
    List<BulkTarget> targets,
  ) => runner.run(
    targets: targets,
    config: _config,
    resolveRefWavPath: null,
    onProgress: progress.add,
    onEpisodeDone: finished.add,
  );

  Future<void> storeRevised(String fileName) async {
    final id = await repository.createEpisode(
      fileName: fileName,
      sampleRate: 24000,
      status: TtsEpisodeStatus.completed,
      textHash: computeContentHash('改稿前。'),
    );
    await repository.insertSegment(
      episodeId: id,
      segmentIndex: 0,
      text: '改稿前。',
      textOffset: 0,
      textLength: 4,
      audioData: Uint8List(4),
      sampleCount: 2,
    );
  }

  Future<List<String>> storedTexts(String fileName) async {
    final episode = await repository.findEpisodeByFileName(fileName);
    if (episode == null) return [];
    return [
      for (final s in await repository.getSegments(episode.id))
        if (s.audioData != null) s.text,
    ];
  }

  test('generates the episodes in order with one model load', () async {
    final worker = ScriptedTtsIsolate();
    final runner = runnerWith([worker]);

    final outcome = await run(runner, [episode('a'), episode('b')]);

    expect(worker.spoken, ['a一。', 'a二。', 'b一。', 'b二。']);
    expect(worker.loads, 1);
    expect(worker.disposed, isTrue);
    expect(outcome.completed, ['a.txt', 'b.txt']);
    expect(outcome.failures, isEmpty);
    expect(outcome.cancelled, isFalse);
    expect(outcome.stoppedBy, isNull);
    expect(finished, ['a.txt', 'b.txt']);
    expect(await repository.getAllEpisodeStatuses(), {
      'a.txt': TtsEpisodeStatus.completed,
      'b.txt': TtsEpisodeStatus.completed,
    });
    expect(inhibitor.calls, ['acquire', 'release']);
  });

  test('reports the episode, the sentence and the model load', () async {
    final runner = runnerWith([ScriptedTtsIsolate()]);

    await run(runner, [episode('a'), episode('b')]);

    expect(
      progress.first,
      const BulkProgress(
        fileName: 'a.txt',
        episode: 1,
        episodeCount: 2,
        sentence: 1,
        sentenceCount: 2,
        loadingModel: true,
      ),
    );
    expect(
      progress.last,
      const BulkProgress(
        fileName: 'b.txt',
        episode: 2,
        episodeCount: 2,
        sentence: 2,
        sentenceCount: 2,
        loadingModel: false,
      ),
    );
    expect(progress.where((e) => e.loadingModel), hasLength(1));
  });

  test('a finished episode loads no model', () async {
    final target = episode('a');
    await run(runnerWith([ScriptedTtsIsolate()]), [target]);

    final worker = ScriptedTtsIsolate();
    final outcome = await run(runnerWith([worker]), [target]);

    expect(worker.loads, 0);
    expect(outcome.completed, ['a.txt']);
  });

  group('failures', () {
    test('a failed sentence moves on to the next episode', () async {
      final worker = ScriptedTtsIsolate(failures: {'b二。': 'boom'});
      final runner = runnerWith([worker]);

      final outcome = await run(runner, [
        episode('a'),
        episode('b'),
        episode('c'),
      ]);

      expect(outcome.completed, ['a.txt', 'c.txt']);
      expect(outcome.failures, [
        const BulkFailure(
          fileName: 'b.txt',
          kind: BulkFailureKind.engine,
          reason: 'boom',
        ),
      ]);
      expect(await storedTexts('b.txt'), ['b一。']);
      expect(finished, ['a.txt', 'b.txt', 'c.txt']);
      expect(inhibitor.calls, ['acquire', 'release']);
    });

    test('an unreadable file moves on too', () async {
      final runner = runnerWith([ScriptedTtsIsolate()]);
      final gone = episode('a');
      File(gone.path).deleteSync();

      final outcome = await run(runner, [gone, episode('b')]);

      expect(outcome.completed, ['b.txt']);
      expect(outcome.failures.single.kind, BulkFailureKind.unreadable);
    });

    test('a failed model load stops everything', () async {
      final worker = ScriptedTtsIsolate(loadError: 'unreadable model');
      final runner = runnerWith([worker]);

      final outcome = await run(runner, [episode('a'), episode('b')]);

      expect(worker.loads, 1);
      expect(outcome.completed, isEmpty);
      expect(outcome.failures, isEmpty);
      expect(
        outcome.stoppedBy,
        const BulkFailure(
          fileName: 'a.txt',
          kind: BulkFailureKind.engine,
          reason: 'unreadable model',
        ),
      );
      expect(inhibitor.calls, ['acquire', 'release']);
    });

    test('a dead worker stops everything', () async {
      final worker = ScriptedTtsIsolate(deadly: {'a二。'});
      final runner = runnerWith([worker]);

      final outcome = await run(runner, [episode('a'), episode('b')]);

      expect(worker.spoken, ['a一。', 'a二。']);
      expect(outcome.stoppedBy?.reason, 'worker crashed');
      expect(await storedTexts('a.txt'), ['a一。']);
    });

    test('audio that cannot be stored stops everything', () async {
      final worker = ScriptedTtsIsolate();
      final runner = runnerWith([
        worker,
      ], store: _FullDiskRepository(database, failAt: 'a二。'));

      final outcome = await run(runner, [episode('a'), episode('b')]);

      expect(worker.spoken, ['a一。', 'a二。']);
      expect(outcome.stoppedBy?.kind, BulkFailureKind.storage);
      expect(outcome.stoppedBy?.reason, contains('disk is full'));
      expect(await storedTexts('a.txt'), ['a一。']);
      expect(worker.disposed, isTrue);
      expect(inhibitor.calls, ['acquire', 'release']);
    });
  });

  group('cancel', () {
    test('stops at once, and a later run continues', () async {
      final worker = ScriptedTtsIsolate(pending: {'b二。'});
      final runner = runnerWith([worker]);
      final targets = [episode('a'), episode('b'), episode('c')];

      final running = run(runner, targets);
      await waitUntil(() => worker.spoken.length == 4);
      runner.cancel();
      final outcome = await running;

      expect(outcome.cancelled, isTrue);
      expect(outcome.completed, ['a.txt']);
      expect(outcome.failures, isEmpty);
      expect(outcome.stoppedBy, isNull);
      expect(await storedTexts('b.txt'), ['b一。']);
      expect(await repository.findEpisodeByFileName('c.txt'), isNull);
      expect(inhibitor.calls, ['acquire', 'release']);

      final second = ScriptedTtsIsolate();
      await run(runnerWith([second]), targets);
      expect(second.spoken, ['b二。', 'c一。', 'c二。']);
    });

    test('before anything started, generates nothing', () async {
      final worker = ScriptedTtsIsolate();
      final runner = runnerWith([worker]);

      final running = run(runner, [episode('a')]);
      runner.cancel();

      expect((await running).cancelled, isTrue);
      expect(worker.spoken, isEmpty);
    });
  });

  group('revised episodes', () {
    test('are rebuilt once agreed to', () async {
      final target = episode('a', rebuild: true);
      await storeRevised('a.txt');

      final outcome = await run(runnerWith([ScriptedTtsIsolate()]), [target]);

      expect(outcome.completed, ['a.txt']);
      expect(await storedTexts('a.txt'), ['a一。', 'a二。']);
    });

    test('keep their audio until their turn comes', () async {
      final worker = ScriptedTtsIsolate(pending: {'a一。'});
      final runner = runnerWith([worker]);
      final targets = [episode('a'), episode('b', rebuild: true)];
      await storeRevised('b.txt');

      final running = run(runner, targets);
      await waitUntil(() => worker.spoken.isNotEmpty);
      runner.cancel();
      await running;

      expect(await storedTexts('b.txt'), ['改稿前。']);
    });

    test('keep their audio when the model does not load', () async {
      final target = episode('a', rebuild: true);
      await storeRevised('a.txt');

      final outcome = await run(
        runnerWith([ScriptedTtsIsolate(loadError: 'unreadable model')]),
        [target],
      );

      expect(outcome.stoppedBy?.reason, 'unreadable model');
      expect(await storedTexts('a.txt'), ['改稿前。']);
    });

    test('keep their audio when cancelled during the model load', () async {
      final target = episode('a', rebuild: true);
      await storeRevised('a.txt');
      final worker = ScriptedTtsIsolate(loadPending: true);
      final runner = runnerWith([worker]);

      final running = run(runner, [target]);
      await waitUntil(() => worker.loads == 1);
      expect(progress.last.loadingModel, isTrue);
      runner.cancel();

      expect((await running).cancelled, isTrue);
      expect(await storedTexts('a.txt'), ['改稿前。']);
    });

    test('are left alone when the text changed after selection', () async {
      final targets = [episode('a'), episode('b')];
      await storeRevised('a.txt');

      final outcome = await run(runnerWith([ScriptedTtsIsolate()]), targets);

      expect(await storedTexts('a.txt'), ['改稿前。']);
      expect(outcome.failures.single.fileName, 'a.txt');
      expect(outcome.failures.single.kind, BulkFailureKind.textChanged);
      expect(outcome.completed, ['b.txt']);
    });
  });

  group('the background on iOS', () {
    late AppLifecycleForegroundGate gate;
    void goBack() => gate.didChangeAppLifecycleState(AppLifecycleState.paused);
    void goFront() =>
        gate.didChangeAppLifecycleState(AppLifecycleState.resumed);

    setUp(() => gate = AppLifecycleForegroundGate());

    test('holds the next sentence until the app is back', () async {
      final worker = ScriptedTtsIsolate(
        onSynthesize: (text) {
          if (text == 'a一。') goBack();
        },
      );
      final runner = runnerWith([worker], gate: gate);

      final running = run(runner, [episode('a')]);
      await waitUntil(() => worker.spoken.isNotEmpty);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // The sentence in flight succeeded and is kept; the next waits.
      expect(worker.spoken, ['a一。']);
      expect(await storedTexts('a.txt'), ['a一。']);

      goFront();
      expect((await running).completed, ['a.txt']);
      expect(worker.loads, 1);
    });

    test('retries a sentence it cut off, with a fresh session', () async {
      final first = ScriptedTtsIsolate(
        failures: {'a二。': 'command buffer failed'},
        onSynthesize: (text) {
          if (text == 'a二。') goBack();
        },
      );
      final second = ScriptedTtsIsolate();
      final runner = runnerWith([first, second], gate: gate);

      final running = run(runner, [episode('a')]);
      await waitUntil(() => first.disposed);
      await pumpEventQueue();
      expect(second.loads, 0);

      goFront();
      final outcome = await running;
      expect(outcome.completed, ['a.txt']);
      expect(outcome.failures, isEmpty);
      expect(second.spoken, ['a二。']);
      expect(second.disposed, isTrue);
    });

    for (final rebuild in [false, true]) {
      // The worker may still be inside the native load when its answer is
      // overdue: a second worker would hold a second model beside it.
      test('a load it cut off is retried by the same worker '
          '(rebuild: $rebuild)', () async {
        final target = episode('a', rebuild: rebuild);
        if (rebuild) await storeRevised('a.txt');
        final worker = ScriptedTtsIsolate();
        worker.onLoad = () {
          worker.loadError = worker.loads == 1 ? 'Model load timed out' : null;
          if (worker.loads == 1) goBack();
        };
        final runner = runnerWith([worker], gate: gate);

        final running = run(runner, [target]);
        await waitUntil(() => worker.loads == 1);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(worker.loads, 1);
        expect(worker.disposed, isFalse);

        goFront();
        expect((await running).completed, ['a.txt']);
        expect(worker.loads, 2);
        expect(await storedTexts('a.txt'), ['a一。', 'a二。']);
      });
    }

    test('a failure in front is still a failure', () async {
      goBack();
      goFront();
      final worker = ScriptedTtsIsolate(failures: {'a一。': 'boom'});

      final outcome = await run(runnerWith([worker], gate: gate), [
        episode('a'),
      ]);

      expect(outcome.failures.single.reason, 'boom');
    });

    test('can be cancelled while it waits', () async {
      goBack();
      final worker = ScriptedTtsIsolate();
      final runner = runnerWith([worker], gate: gate);

      final running = run(runner, [episode('a')]);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      runner.cancel();

      expect((await running).cancelled, isTrue);
      expect(worker.loads, 0);
      expect(inhibitor.calls, ['acquire', 'release']);
    });
  });
}
