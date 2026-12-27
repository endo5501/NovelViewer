import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_episode_generator.dart';
import 'package:novel_viewer/features/tts/data/tts_session.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/domain/tts_segment.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/scripted_tts_isolate.dart';

const _config = IrodoriEngineConfig(
  modelDir: '/fake/model',
  sampleRate: 24000,
  variant: IrodoriModelVariant.v3,
  speakerGuidanceScale: 5.0,
  captionGuidanceScale: 3.0,
  numInferenceSteps: 40,
);

class _NoAudioReads extends TtsAudioRepository {
  _NoAudioReads(super.database);

  @override
  Future<List<TtsSegment>> getSegments(int episodeId) =>
      throw StateError('read the audio of every sentence');
}

void main() {
  late Directory tempDir;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('tts_episode_gen_');
    database = TtsAudioDatabase(tempDir.path);
    repository = TtsAudioRepository(database);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<TtsEpisodeGenerator> load(
    TtsSession session, {
    String fileName = '001.txt',
    String text = '文1。文2。文3。',
  }) async {
    final generator = TtsEpisodeGenerator(
      session: session,
      repository: repository,
      textSegmenter: const TextSegmenter(),
    );
    await generator.load(text: text, fileName: fileName, sampleRate: 24000);
    return generator;
  }

  test('loading an episode reads none of its audio', () async {
    final session = TtsSession(isolate: ScriptedTtsIsolate());
    addTearDown(session.dispose);
    await (await load(
      session,
    )).generateAll(config: _config, resolveRefWavPath: null);

    // A long episode is tens of megabytes, beside a loaded model.
    repository = _NoAudioReads(database);
    final generator = await load(session);

    expect(generator.segments.map((s) => s.hasAudio), everyElement(isTrue));
  });

  test('two episodes share one session and one model load', () async {
    final isolate = ScriptedTtsIsolate();
    final session = TtsSession(isolate: isolate);
    addTearDown(session.dispose);

    for (final name in ['001.txt', '002.txt']) {
      final generator = await load(session, fileName: name);
      final outcome = await generator.generateAll(
        config: _config,
        resolveRefWavPath: null,
      );
      expect(outcome, isA<TtsGenerationCompleted>());
    }

    expect(isolate.loads, 1);
    expect(isolate.disposed, isFalse);
    expect(await repository.getAllEpisodeStatuses(), {
      '001.txt': TtsEpisodeStatus.completed,
      '002.txt': TtsEpisodeStatus.completed,
    });
  });

  test('a failed sentence ends the run with its reason', () async {
    final isolate = ScriptedTtsIsolate(failures: {'文2。': 'boom'});
    final session = TtsSession(isolate: isolate);
    addTearDown(session.dispose);
    final generator = await load(session);

    final outcome = await generator.generateAll(
      config: _config,
      resolveRefWavPath: null,
    );

    expect(
      outcome,
      isA<TtsGenerationFailed>()
          .having((f) => f.kind, 'kind', TtsGenerationFailureKind.synthesis)
          .having((f) => f.reason, 'reason', 'boom'),
    );
    expect(isolate.spoken, ['文1。', '文2。']);
    expect(await repository.getAllEpisodeStatuses(), {
      '001.txt': TtsEpisodeStatus.partial,
    });
  });

  test('a failed model load is told apart from a failed sentence', () async {
    final session = TtsSession(
      isolate: ScriptedTtsIsolate(loadError: 'unreadable model'),
    );
    addTearDown(session.dispose);
    final generator = await load(session);

    final outcome = await generator.generateAll(
      config: _config,
      resolveRefWavPath: null,
    );

    expect(
      outcome,
      isA<TtsGenerationFailed>()
          .having((f) => f.kind, 'kind', TtsGenerationFailureKind.modelLoad)
          .having((f) => f.reason, 'reason', 'unreadable model'),
    );
  });

  test('a cancelled run says so and keeps what it stored', () async {
    final isolate = ScriptedTtsIsolate(pending: {'文2。'});
    final session = TtsSession(isolate: isolate);
    addTearDown(session.dispose);
    final generator = await load(session);

    final run = generator.generateAll(config: _config, resolveRefWavPath: null);
    await waitUntil(() => isolate.spoken.length == 2);
    generator.cancel();

    expect(await run, isA<TtsGenerationCancelled>());
    expect(isolate.aborts, greaterThan(0));
    final episode = await repository.findEpisodeByFileName('001.txt');
    expect(await repository.getGeneratedSegmentCount(episode!.id), 1);
    expect(episode.status, TtsEpisodeStatus.partial);
  });

  test('beforeWork is awaited before the load and each synthesis', () async {
    final isolate = ScriptedTtsIsolate();
    final session = TtsSession(isolate: isolate);
    addTearDown(session.dispose);
    final generator = await load(session, text: '文1。文2。');
    final seen = <(int, int)>[];

    await generator.generateAll(
      config: _config,
      resolveRefWavPath: null,
      beforeWork: () async => seen.add((isolate.loads, isolate.spoken.length)),
    );

    // (loads, sentences) at each call: before the load, before sentence 1,
    // then around sentence 2, whose load is a no-op.
    expect(seen, [(0, 0), (1, 0), (1, 1), (1, 1)]);
  });

  test('a cancel while beforeWork waits starts nothing', () async {
    final isolate = ScriptedTtsIsolate();
    final session = TtsSession(isolate: isolate);
    addTearDown(session.dispose);
    final generator = await load(session);

    final outcome = await generator.generateAll(
      config: _config,
      resolveRefWavPath: null,
      beforeWork: () async => generator.cancel(),
    );

    expect(outcome, isA<TtsGenerationCancelled>());
    expect(isolate.loads, 0);
    expect(isolate.spoken, isEmpty);
  });
}
