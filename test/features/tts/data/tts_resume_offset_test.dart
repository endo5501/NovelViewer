import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/tts_streaming_controller.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

/// Where the controller says playback would go on. Each episode holds two
/// sentences, the second starting at 5.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlaybackHarness h;
  late ManualAudioPlayer player;
  late TtsStreamingController controller;
  TtsFollowingEpisode? next;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    h = await PlaybackHarness.withContainer();
    next = null;
  });

  tearDown(() async {
    await controller.stop();
    await h.dispose();
  });

  Future<TtsStartOutcome> start({int? from}) {
    player = ManualAudioPlayer();
    controller = TtsStreamingController(
      read: h.container.read,
      ttsIsolate: h.worker,
      audioPlayer: player,
      repository: h.repository,
      tempDirPath: h.root.path,
      bufferDrainDelay: Duration.zero,
      nextEpisode: () async => next,
    );
    return controller.start(
      text: PlaybackHarness.textOf('1_a'),
      fileName: '1_a.txt',
      config: TtsEngineConfig.resolveFromReader(
        h.container.read,
        TtsEngineType.irodori,
      ),
      modelsReady: true,
      startOffset: from,
      resolveRefWavPath: null,
    );
  }

  Future<void> sounding(int count) =>
      waitUntil(() => player.played.length == count);

  TtsFollowingEpisode following(String name) => TtsFollowingEpisode(
    fileName: '$name.txt',
    text: PlaybackHarness.textOf(name),
  );

  test('is the sentence that began to sound last', () async {
    h.worker = ScriptedTtsIsolate(pending: {'1_a二。'});
    final run = start();
    expect(controller.hasSounded, isFalse);
    await sounding(1);
    expect(controller.hasSounded, isTrue);
    expect(controller.resumeOffset, 0);

    // Still that one while the next is generated.
    player.finish();
    await waitUntil(() => h.worker.spoken.length == 2);
    expect(controller.resumeOffset, 0);
    h.worker.succeed();
    await sounding(2);
    expect(controller.resumeOffset, 5);
    await controller.stop();
    await run;
    expect(controller.resumeOffset, 5);
  });

  test('is nowhere once the episode is read to its end', () async {
    await h.store('1_a');
    final run = start(from: 5);
    await sounding(1);
    expect(controller.resumeOffset, 5);
    player.finish();
    await run;
    expect(controller.hasSounded, isTrue);
    expect(controller.resumeOffset, isNull);
  });

  test('is the beginning of an episode just entered', () async {
    await h.store('1_a');
    await h.store('2_b');
    final run = start(from: 5);
    await sounding(1);
    await controller.pause();
    controller.moveTo(following('2_b'));
    // Entered, and held before its first sentence by the pause.
    await waitUntil(() => controller.resumeOffset == 0);
    expect(player.played, hasLength(1));
    await controller.stop();
    await run;
  });

  test('is the beginning after returning there', () async {
    await h.store('1_a');
    final run = start(from: 5);
    await sounding(1);
    await controller.pause();
    controller.restart();
    await waitUntil(() => controller.resumeOffset == 0);
    await controller.stop();
    await run;
  });

  test('stays at the last sentence that sounded when one fails', () async {
    h.worker = ScriptedTtsIsolate(failures: {'1_a二。': 'no'});
    final run = start();
    await sounding(1);
    player.finish();
    expect(await run, TtsStartOutcome.failed);
    expect(controller.resumeOffset, 0);
  });

  test('has not sounded when the first sentence fails', () async {
    h.worker = ScriptedTtsIsolate(failures: {'1_a一。': 'no'});
    expect(await start(), TtsStartOutcome.failed);
    expect(controller.hasSounded, isFalse);
  });
}
