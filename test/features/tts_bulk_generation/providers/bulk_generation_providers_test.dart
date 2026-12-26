import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/data/novel_database.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_progress_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_session.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_model_readiness_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/bulk_generator.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/sleep_inhibitor.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/tts_multi_episode_runner.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../helpers/db_provider_container.dart';
import '../../tts/support/scripted_tts_isolate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late String folder;
  late ProviderContainer container;
  late NovelDatabase novels;
  late ScriptedTtsIsolate worker;
  late TtsModelReadiness readiness;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    root = Directory.systemTemp.createTempSync('bulk_providers_');
    folder = p.join(root.path, 'narou_n1234ab');
    Directory(folder).createSync();
    for (final name in ['1_a', '2_b']) {
      File(p.join(folder, '$name.txt')).writeAsStringSync('$name一。$name二。');
    }
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    novels = NovelDatabase(dbDirPath: root.path);
    worker = ScriptedTtsIsolate();
    readiness = TtsModelReadiness.ready;
    container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue(root.path),
        novelDatabaseProvider.overrideWithValue(novels),
        ttsEngineTypeProvider.overrideWith(_Qwen3.new),
        ttsModelDirProvider.overrideWithValue('/fake/model'),
        ttsModelReadinessProvider.overrideWith((ref, _) => readiness),
        sleepInhibitorProvider.overrideWithValue(const NoSleepInhibitor()),
        bulkSessionFactoryProvider.overrideWithValue(
          () => TtsSession(isolate: worker),
        ),
      ],
    );
  });

  tearDown(() async {
    await disposeContainerWithDatabases(container);
    await novels.close();
    root.deleteSync(recursive: true);
  });

  BulkGenerator generator() =>
      container.read(bulkGeneratorFactoryProvider)(folderPath: folder);

  List<BulkTarget> targets(List<String> names) => [
    for (final name in names)
      BulkTarget(fileName: '$name.txt', path: p.join(folder, '$name.txt')),
  ];

  Future<BulkOutcome> run(
    BulkGenerator bulk,
    List<String> names, {
    void Function(String)? onDone,
  }) => bulk.run(
    targets(names),
    onProgress: (_) {},
    onEpisodeDone: onDone ?? (_) {},
  );

  test('generates the episodes and lists them as completed', () async {
    final bulk = generator();
    final outcome = await run(bulk, ['1_a', '2_b']);

    expect(outcome.completed, ['1_a.txt', '2_b.txt']);
    expect(worker.spoken, hasLength(4));
    expect([
      for (final e in await bulk.loadEpisodes()) e.state,
    ], everyElement(BulkEpisodeState.completed));
  });

  test('a run is announced while it lasts', () async {
    worker = ScriptedTtsIsolate(pending: {'1_a一。'});
    final bulk = generator();
    expect(container.read(bulkGenerationRunningProvider), isFalse);

    final running = run(bulk, ['1_a']);
    expect(container.read(bulkGenerationRunningProvider), isTrue);

    await waitUntil(() => worker.spoken.isNotEmpty);
    bulk.cancel();
    expect((await running).cancelled, isTrue);
    expect(container.read(bulkGenerationRunningProvider), isFalse);
  });

  test('one generator can run again', () async {
    final bulk = generator();
    await run(bulk, ['1_a']);
    worker = ScriptedTtsIsolate();
    final outcome = await run(bulk, ['2_b']);
    expect(outcome.completed, ['2_b.txt']);
  });

  test('the file list is refreshed after each episode', () async {
    container.read(currentDirectoryProvider.notifier).setDirectory(folder);
    final statuses = container.listen(directoryContentsProvider, (_, _) {});
    final path = p.join(folder, '1_a.txt');
    final state = container.listen(ttsAudioStateProvider(path), (_, _) {});
    await container.read(directoryContentsProvider.future);
    expect(
      await container.read(ttsAudioStateProvider(path).future),
      TtsAudioState.none,
    );

    // The second episode never ends, so only the first can be the cause.
    worker = ScriptedTtsIsolate(pending: {'2_b一。'});
    final bulk = generator();
    final running = run(bulk, ['1_a', '2_b']);
    await waitUntil(() => worker.spoken.length == 3);

    final contents = await container.read(directoryContentsProvider.future);
    expect(contents.ttsStatuses['1_a.txt'], TtsEpisodeStatus.completed);
    expect(
      await container.read(ttsAudioStateProvider(path).future),
      TtsAudioState.ready,
    );

    bulk.cancel();
    await running;
    statuses.close();
    state.close();
  });

  group('the start is blocked', () {
    test('not at all when idle with a model', () {
      expect(generator().startBlock, isNull);
    });

    test('while an episode is read aloud', () {
      container.read(activeStreamingFileProvider.notifier).set('/x/1.txt');
      expect(generator().startBlock, BulkStartBlock.speaking);
    });

    test('while read-aloud is paused', () {
      container
          .read(ttsPlaybackStateProvider.notifier)
          .set(TtsPlaybackState.paused);
      expect(generator().startBlock, BulkStartBlock.speaking);
    });

    test('without the model', () {
      readiness = TtsModelReadiness.needsDownload;
      expect(generator().startBlock, BulkStartBlock.modelNotReady);
    });
  });

  group('the current episode', () {
    test('is the open one', () async {
      container
          .read(selectedFileProvider.notifier)
          .selectFile(
            FileEntry(name: '2_b.txt', path: p.join(folder, '2_b.txt')),
          );
      expect(await generator().currentEpisode(), '2_b.txt');
    });

    test('is the one read last when another novel is open', () async {
      await container
          .read(readingProgressRepositoryProvider)
          .upsert(novelId: 'narou_n1234ab', fileName: '2_b.txt');
      container
          .read(selectedFileProvider.notifier)
          .selectFile(
            FileEntry(name: '1.txt', path: p.join(root.path, 'other', '1.txt')),
          );
      expect(await generator().currentEpisode(), '2_b.txt');
    });

    test('is unknown for a novel never opened', () async {
      expect(await generator().currentEpisode(), isNull);
    });
  });
}

class _Qwen3 extends TtsEngineTypeNotifier {
  @override
  TtsEngineType build() => TtsEngineType.qwen3;
}
