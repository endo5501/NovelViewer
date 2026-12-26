import 'dart:io';

import 'package:flutter/widgets.dart' show TextRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/episode_navigation/domain/file_entry_start_intent.dart';
import 'package:novel_viewer/features/episode_navigation/providers/pending_file_entry_intent_provider.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

/// These run on a bare container, so nothing here depends on a frame being
/// drawn: the same holds for the app in the background.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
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

  Future<void> turn(bool on) =>
      h.container.read(ttsContinuousPlaybackProvider.notifier).set(on);

  Future<void> start(String name) {
    h.open(name);
    return session.start(PlaybackHarness.textOf(name));
  }

  Future<void> sounding(int count) =>
      waitUntil(() => h.players.isNotEmpty && h.player.played.length == count);

  /// Lets the sentences up to the [count]th sound, finishing each.
  Future<void> playThrough(int count, {int from = 1}) async {
    for (var i = from; i <= count; i++) {
      await sounding(i);
      h.player.finish();
    }
  }

  TtsPlaybackNotice? notice() => h.container.read(ttsPlaybackNoticeProvider);

  void expectIncomplete(String episode) => expect(
    notice(),
    isA<TtsPlaybackNextIncomplete>().having(
      (n) => n.episode,
      'episode',
      episode,
    ),
  );

  test('plays on through every complete episode, to the last', () async {
    await turn(true);
    for (final name in ['1_a', '2_b', '3_c']) {
      await h.store(name);
    }
    final paths = <String?>[];
    h.container.listen(activeStreamingFileProvider, (_, p) => paths.add(p));
    final run = start('1_a');
    await playThrough(6);
    await run;

    expect(h.player.played, [
      for (final name in ['1_a', '2_b', '3_c'])
        for (var i = 0; i < 2; i++) PlaybackHarness.wav(name, i),
    ]);
    expect(h.players, hasLength(1));
    expect(h.opened, '3_c.txt');
    // From one episode straight to the next, never through none.
    expect(paths, [h.path('1_a'), h.path('2_b'), h.path('3_c'), null]);
    // The end of the novel is no surprise.
    expect(notice(), isNull);
  });

  test('plays on from the beginning whatever part is on screen', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    h.container
        .read(visibleTextProvider)
        .attach(() => const TextRange(start: 5, end: 10));
    final run = start('1_a');
    await playThrough(3);
    await run;
    expect(h.player.played, [
      PlaybackHarness.wav('1_a', 1),
      PlaybackHarness.wav('2_b', 0),
      PlaybackHarness.wav('2_b', 1),
    ]);
  });

  test('ends after one episode when turned off', () async {
    await h.store('1_a');
    await h.store('2_b');
    final run = start('1_a');
    await playThrough(2);
    await run;
    expect(h.opened, '1_a.txt');
    expect(notice(), isNull);
  });

  test('turning it off meanwhile ends playback with the episode', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    final run = start('1_a');
    await sounding(1);
    await turn(false);
    await playThrough(2);
    await run;
    expect(h.opened, '1_a.txt');
  });

  test('the first episode is generated, and the next played on', () async {
    await turn(true);
    await h.store('2_b');
    final run = start('1_a');
    await playThrough(3);
    await sounding(4);
    expect(h.worker.spoken, ['1_a一。', '1_a二。']);
    expect(h.opened, '2_b.txt');
    await session.stop();
    await run;
  });

  test('the next episode is opened at its beginning', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    final opens = h.container.read(fileOpenRequestProvider);
    final run = start('1_a');
    await playThrough(2);
    await sounding(3);
    expect(
      h.container.read(pendingFileEntryIntentProvider),
      FileEntryStartIntent.fromStart,
    );
    // Only the reader's own opening closes the file browser's drawer.
    expect(h.container.read(fileOpenRequestProvider), opens + 1);
    await session.stop();
    await run;
  });

  test('follows the episode, not the file browser', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    final elsewhere = Directory('${h.root.path}/other')..createSync();
    h.container
        .read(currentDirectoryProvider.notifier)
        .setDirectory(elsewhere.path);
    final run = start('1_a');
    await playThrough(2);
    await sounding(3);
    expect(h.opened, '2_b.txt');
    expect(h.container.read(currentDirectoryProvider), elsewhere.path);
    await session.stop();
    await run;
  });

  group('stops before an episode whose audio is not complete', () {
    Future<void> expectStops() async {
      await turn(true);
      await h.store('1_a');
      final run = start('1_a');
      await playThrough(2);
      await run;
      expect(h.opened, '1_a.txt');
      expect(h.worker.loads, 0);
      expect(
        h.container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.stopped,
      );
      expectIncomplete('2_b');
    }

    test('one sentence is missing', () async {
      await h.store('2_b', sentences: 1);
      await expectStops();
    });

    test('none is stored', expectStops);

    test('its text was revised, whose audio stays', () async {
      final id = await h.store('2_b', madeFrom: '改稿前。二。');
      await expectStops();
      expect(await h.repository.getAudioSegmentCount(id), 2);
    });

    test('its file cannot be read', () async {
      await turn(true);
      await h.store('1_a');
      final run = start('1_a');
      await sounding(1);
      // Listed as the next one, then gone.
      await h.container.read(readingEpisodesProvider.future);
      File(h.path('2_b')).deleteSync();
      await playThrough(2);
      await run;
      expect(h.opened, '1_a.txt');
      expectIncomplete('2_b');
    });
  });

  test('audio that is completed meanwhile is played on into', () async {
    await turn(true);
    await h.store('1_a');
    final run = start('1_a');
    await sounding(1);
    await h.store('2_b');
    await playThrough(2);
    await sounding(3);
    expect(h.opened, '2_b.txt');
    await session.stop();
    await run;
  });

  test('an episode with nothing to read is passed through', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b', sentences: 0, skipped: 2);
    await h.store('3_c');
    final run = start('1_a');
    await playThrough(2);
    await sounding(3);
    expect(h.opened, '3_c.txt');
    await session.stop();
    await run;
  });

  test('a stop during the last sentence opens nothing', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    final run = start('1_a');
    await playThrough(1);
    await sounding(2);
    await session.stop();
    await run;
    expect(h.opened, '1_a.txt');
    expect(notice(), isNull);
  });

  test('a failure is reported and opens nothing', () async {
    await turn(true);
    h.worker = ScriptedTtsIsolate(failures: {'1_a二。': 'no'});
    await h.store('2_b');
    final run = start('1_a');
    await playThrough(1);
    await run;
    expect(notice(), isA<TtsPlaybackFailed>());
    expect(h.opened, '1_a.txt');
  });

  test('opening another episode after moving on stops playback', () async {
    await turn(true);
    await h.store('1_a');
    await h.store('2_b');
    final run = start('1_a');
    await playThrough(2);
    await sounding(3);
    h.open('1_a');
    await run;
    expect(h.container.read(activeStreamingFileProvider), isNull);
    expect(h.opened, '1_a.txt');
  });
}
