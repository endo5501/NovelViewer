import 'dart:ui' show AppExitResponse;

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_model_readiness_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late PlaybackHarness h;
  late TtsPlaybackSession session;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    h = await PlaybackHarness.withContainer();
    session = h.container.read(ttsPlaybackSessionProvider);
  });

  tearDown(() async {
    await session.stop();
    await h.dispose();
  });

  TtsPlaybackState state() => h.container.read(ttsPlaybackStateProvider);
  String? active() => h.container.read(activeStreamingFileProvider);

  Future<void> start(String name) =>
      session.start(PlaybackHarness.textOf(name));

  Future<void> sounding(int count) =>
      waitUntil(() => h.players.isNotEmpty && h.player.played.length == count);

  test('plays the open episode to its end', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    expect(active(), h.path('1_a'));

    await sounding(1);
    expect(state(), TtsPlaybackState.playing);
    h.player.finish();
    await sounding(2);
    h.player.finish();
    await run;

    expect(h.player.played, [
      PlaybackHarness.wav('1_a', 0),
      PlaybackHarness.wav('1_a', 1),
    ]);
    expect(state(), TtsPlaybackState.stopped);
    expect(active(), isNull);
    expect(h.player.isDisposed, isTrue);
    expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
  });

  test('pauses and resumes', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);

    await session.pause();
    expect(state(), TtsPlaybackState.paused);
    await session.resume();
    expect(state(), TtsPlaybackState.playing);

    await session.stop();
    await run;
    expect(state(), TtsPlaybackState.stopped);
    expect(active(), isNull);
  });

  test('opening another episode stops it', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);

    h.open('2_b');
    await run;

    expect(state(), TtsPlaybackState.stopped);
    expect(active(), isNull);
    expect(h.opened, '2_b.txt');
  });

  test('closing the episode stops it', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);
    h.container.read(selectedFileProvider.notifier).clear();
    await run;
    expect(state(), TtsPlaybackState.stopped);
  });

  test('a stop request stops it', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);
    h.container.read(ttsStopRequestProvider.notifier).request();
    await run;
    expect(state(), TtsPlaybackState.stopped);
  });

  test('a second start while one plays is ignored', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await start('1_a');
    await sounding(1);
    expect(h.players, hasLength(1));
    await session.stop();
    await run;
  });

  test('does not start during a bulk run', () async {
    h.open('1_a');
    h.container.read(bulkGenerationRunningProvider.notifier).set(true);
    await start('1_a');
    expect(active(), isNull);
    expect(h.players, isEmpty);
  });

  test('quitting the app stops it before the exit', () async {
    await h.store('1_a');
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);
    expect(await binding.handleRequestAppExit(), AppExitResponse.exit);
    expect(h.player.isDisposed, isTrue);
    await run;
  });

  test('a start right after a stop is not undone by that stop', () async {
    await h.store('1_a');
    h.open('1_a');
    final first = start('1_a');
    await sounding(1);

    final stopping = session.stop();
    final second = start('1_a');
    await stopping;
    await first;

    await waitUntil(() => h.players.length == 2 && h.player.isPlaying);
    expect(state(), TtsPlaybackState.playing);
    expect(active(), h.path('1_a'));
    await session.pause();
    expect(state(), TtsPlaybackState.paused);

    await session.stop();
    await second;
    expect(active(), isNull);
  });

  test('uses the audio beside the episode, wherever the browser is', () async {
    await h.store('1_a');
    h.container
        .read(currentDirectoryProvider.notifier)
        .setDirectory(h.root.path);
    h.open('1_a');
    final run = start('1_a');
    await sounding(1);
    expect(h.player.played.single, PlaybackHarness.wav('1_a', 0));
    expect(h.worker.spoken, isEmpty);
    await session.stop();
    await run;
  });

  test('a failure is reported with its reason', () async {
    h.worker = ScriptedTtsIsolate(failures: {'1_a一。': 'engine says no'});
    h.open('1_a');
    await start('1_a');

    final notice = h.container.read(ttsPlaybackNoticeProvider);
    expect(notice, isA<TtsPlaybackFailed>());
    notice as TtsPlaybackFailed;
    expect(notice.reason, 'engine says no');
    expect(notice.fileName, '1_a.txt');
    expect(state(), TtsPlaybackState.stopped);
  });

  test('a missing model is reported', () async {
    h.readiness = TtsModelReadiness.needsDownload;
    h.open('1_a');
    await start('1_a');
    expect(
      h.container.read(ttsPlaybackNoticeProvider),
      isA<TtsPlaybackModelNotReady>(),
    );
  });

  test('a stop is not reported', () async {
    h.worker = ScriptedTtsIsolate(pending: {'1_a一。'});
    h.open('1_a');
    final run = start('1_a');
    await waitUntil(() => h.worker.spoken.isNotEmpty);
    await session.stop();
    await run;
    expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
  });

  test('the state of the episode is refreshed at the end', () async {
    h.open('1_a');
    final watched = h.container.listen(
      ttsAudioStateProvider(h.path('1_a')),
      (_, _) {},
    );
    final run = start('1_a');
    await sounding(1);
    h.player.finish();
    await sounding(2);
    h.player.finish();
    await run;
    expect(
      await h.container.read(ttsAudioStateProvider(h.path('1_a')).future),
      TtsAudioState.ready,
    );
    expect(
      (await h.repository.findEpisodeByFileName('1_a.txt'))!.status,
      TtsEpisodeStatus.completed,
    );
    watched.close();
  });
}
