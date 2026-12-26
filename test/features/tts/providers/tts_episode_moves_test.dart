import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart' show AppLifecycleState, TextRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

/// Moves between episodes, with continuing into the next one turned off:
/// they do not depend on it.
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

  Future<void> storeAll() async {
    for (final name in ['1_a', '2_b', '3_c']) {
      await h.store(name);
    }
  }

  void start(String name) {
    h.open(name);
    session.start(PlaybackHarness.textOf(name)).ignore();
  }

  Future<void> sounding(int count) =>
      waitUntil(() => h.players.isNotEmpty && h.player.played.length == count);

  Future<void> expectSounds(int count, String name, int sentence) async {
    await sounding(count);
    expect(h.player.played.last, PlaybackHarness.wav(name, sentence));
    expect(h.opened, '$name.txt');
    expect(h.container.read(activeStreamingFileProvider), h.path(name));
  }

  TtsPlaybackState state() => h.container.read(ttsPlaybackStateProvider);

  /// Long enough for a move that should not happen to have happened.
  Future<void> nothingMore() =>
      Future<void>.delayed(const Duration(milliseconds: 60));

  void later() => h.stopwatch.elapsed = const Duration(minutes: 1);

  group('next', () {
    test('plays the next episode from its beginning', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      await session.next();
      await expectSounds(2, '3_c', 0);
      h.player.finish();
      await expectSounds(3, '3_c', 1);
      expect(h.players, hasLength(1));
    });

    test('starts at the beginning whatever part is on screen', () async {
      await storeAll();
      h.container
          .read(visibleTextProvider)
          .attach(() => const TextRange(start: 5, end: 10));
      start('1_a');
      await expectSounds(1, '1_a', 1);
      await session.next();
      await expectSounds(2, '2_b', 0);
      await session.previous();
      await expectSounds(3, '1_a', 0);
    });

    test('an incomplete next episode leaves playback alone', () async {
      await h.store('1_a');
      await h.store('2_b', sentences: 1);
      start('1_a');
      await sounding(1);
      await session.next();
      await nothingMore();
      expect(h.player.isPlaying, isTrue);
      expect(h.player.played, hasLength(1));
      expect(h.opened, '1_a.txt');
      expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
    });

    test('the last episode has nowhere to go', () async {
      await storeAll();
      start('3_c');
      await sounding(1);
      await session.next();
      await nothingMore();
      expect(h.player.isPlaying, isTrue);
      expect(h.opened, '3_c.txt');
    });

    test('while paused stays paused, and resumes from the beginning', () async {
      await storeAll();
      start('1_a');
      await sounding(1);
      await session.pause();
      await session.next();
      await waitUntil(() => h.opened == '2_b.txt');
      await nothingMore();
      expect(state(), TtsPlaybackState.paused);
      expect(h.player.played, hasLength(1));

      await session.resume();
      await expectSounds(2, '2_b', 0);
      expect(state(), TtsPlaybackState.playing);
    });

    test('pressed twice goes two episodes ahead', () async {
      await storeAll();
      start('1_a');
      await sounding(1);
      await Future.wait([session.next(), session.next()]);
      await waitUntil(() => h.opened == '3_c.txt');
      await waitUntil(() => h.player.isPlaying);
      expect(h.player.played.last, PlaybackHarness.wav('3_c', 0));
    });

    test('a sentence being generated is stored but not played', () async {
      h.worker = ScriptedTtsIsolate(pending: {'1_a一。'});
      await h.store('2_b');
      start('1_a');
      await waitUntil(() => h.worker.spoken.isNotEmpty);
      await session.next();
      await nothingMore();
      expect(h.opened, '1_a.txt');
      expect(h.worker.aborts, 0);

      h.worker.succeed();
      await expectSounds(1, '2_b', 0);
      final id = (await h.repository.findEpisodeByFileName('1_a.txt'))!.id;
      expect(await h.repository.getAudioSegmentCount(id), 1);
    });

    for (final (what, change) in [
      ('is revised', (PlaybackHarness h) => h.write('2_b', '改稿した文。')),
      (
        'can no longer be read',
        (PlaybackHarness h) => File(h.path('2_b')).deleteSync(),
      ),
    ]) {
      test(
        'an episode that $what after it was judged is not entered',
        () async {
          h.worker = ScriptedTtsIsolate(pending: {'1_a一。'});
          await h.store('2_b');
          start('1_a');
          await waitUntil(() => h.worker.spoken.isNotEmpty);
          await session.next();
          change(h);

          h.worker.succeed();
          await waitUntil(() => state() == TtsPlaybackState.stopped);
          await nothingMore();
          expect(h.players.expand((player) => player.played), isEmpty);
          expect(h.opened, '1_a.txt');
          expect(
            h.container.read(ttsPlaybackNoticeProvider),
            isA<TtsPlaybackNextIncomplete>(),
          );
          final id = (await h.repository.findEpisodeByFileName('2_b.txt'))!.id;
          expect(await h.repository.getAudioSegmentCount(id), 2);
        },
      );
    }

    test('a stop while the next episode is judged opens nothing', () async {
      await storeAll();
      start('1_a');
      await sounding(1);
      final moving = session.next();
      await session.stop();
      await moving;
      await nothingMore();
      expect(h.opened, '1_a.txt');
      expect(state(), TtsPlaybackState.stopped);
    });

    test('nothing happens with no playback', () async {
      await storeAll();
      h.open('1_a');
      await session.next();
      await session.previous();
      expect(h.opened, '1_a.txt');
      expect(h.players, isEmpty);
    });
  });

  group('previous', () {
    test('returns to the beginning of the episode', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      h.player.finish();
      await sounding(2);
      later();
      await session.previous();
      await expectSounds(3, '2_b', 0);
    });

    test('again within three seconds goes to the episode before', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      later();
      await session.previous();
      await expectSounds(2, '2_b', 0);
      h.stopwatch.elapsed = const Duration(milliseconds: 2900);
      await session.previous();
      await expectSounds(3, '1_a', 0);
    });

    test('pressed twice at once goes to the episode before', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      later();
      await Future.wait([session.previous(), session.previous()]);
      await waitUntil(() => h.opened == '1_a.txt');
      await waitUntil(() => h.player.isPlaying);
      expect(h.player.played.last, PlaybackHarness.wav('1_a', 0));
    });

    test('an incomplete episode before is not entered', () async {
      await h.store('2_b');
      start('2_b');
      await sounding(1);
      await session.previous();
      await expectSounds(2, '2_b', 0);
    });

    test('a start from the middle returns to the beginning', () async {
      await storeAll();
      h.open('2_b');
      h.container
          .read(selectedTextProvider.notifier)
          .setSelection(const ViewerSelection(text: '2', plainTextOffset: 5));
      session.start(PlaybackHarness.textOf('2_b')).ignore();
      await expectSounds(1, '2_b', 1);
      await session.previous();
      await expectSounds(2, '2_b', 0);
    });

    test('time spent paused does not count', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      expect(h.stopwatch.isRunning, isTrue);
      await session.pause();
      expect(h.stopwatch.isRunning, isFalse);
      await session.resume();
      expect(h.stopwatch.isRunning, isTrue);
    });

    test('while paused stays paused', () async {
      await storeAll();
      start('2_b');
      await sounding(1);
      later();
      await session.pause();
      await session.previous();
      await nothingMore();
      expect(state(), TtsPlaybackState.paused);
      expect(h.player.played, hasLength(1));
      await session.resume();
      await expectSounds(2, '2_b', 0);
    });
  });

  test('a playback waiting for the front plays the next episode', () async {
    h.gate.didChangeAppLifecycleState(AppLifecycleState.paused);
    await h.store('2_b');
    start('1_a');
    await waitUntil(() => state() == TtsPlaybackState.paused);
    await session.resume();
    expect(state(), TtsPlaybackState.paused);

    await session.next();
    await waitUntil(() => h.opened == '2_b.txt');
    await nothingMore();
    expect(h.players.last.played, isEmpty);
    await session.resume();
    await expectSounds(1, '2_b', 0);
    expect(h.worker.loads, 0);
  });

  group('an episode with nothing to read', () {
    test('is stepped over by next', () async {
      await h.store('1_a');
      await h.store('2_b', sentences: 0, skipped: 2);
      await h.store('3_c');
      start('1_a');
      await sounding(1);
      await session.next();
      await expectSounds(2, '3_c', 0);
    });

    test('is stepped over by previous', () async {
      await h.store('1_a');
      await h.store('2_b', sentences: 0, skipped: 2);
      await h.store('3_c');
      start('3_c');
      await sounding(1);
      await session.previous();
      await expectSounds(2, '1_a', 0);
    });

    test('leaves playback alone when no other follows', () async {
      await h.store('2_b');
      h.write('3_c', '');
      start('2_b');
      await sounding(1);
      await session.next();
      await nothingMore();
      expect(h.player.isPlaying, isTrue);
      expect(h.opened, '2_b.txt');
    });
  });

  test(
    'leaving before anything was generated keeps no empty episode',
    () async {
      await h.store('2_b');
      final loading = Completer<void>();
      h.worker = ScriptedTtsIsolate(
        loadPending: true,
        onLoad: loading.complete,
      );
      start('1_a');
      await loading.future;
      await session.next();
      h.worker.finishLoad();
      await expectSounds(1, '2_b', 0);
      expect(await h.repository.findEpisodeByFileName('1_a.txt'), isNull);
    },
  );

  test('the model is given up once only stored audio follows', () async {
    await h.store('2_b');
    start('1_a');
    await sounding(1);
    expect(h.worker.loads, 1);
    expect(h.worker.disposed, isFalse);
    await session.next();
    await sounding(2);
    await waitUntil(() => h.worker.disposed);
    expect(h.player.isPlaying, isTrue);
  });
}
