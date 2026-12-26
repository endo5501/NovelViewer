import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the setting', () {
    Future<ProviderContainer> launch() async {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(
            await SharedPreferences.getInstance(),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('is 1.0 until one is chosen, which outlives a restart', () async {
      SharedPreferences.setMockInitialValues({});
      final first = await launch();
      expect(first.read(ttsPlaybackSpeedProvider), 1.0);
      await first.read(ttsPlaybackSpeedProvider.notifier).set(1.75);
      expect(first.read(ttsPlaybackSpeedProvider), 1.75);

      expect((await launch()).read(ttsPlaybackSpeedProvider), 1.75);
    });

    test('a stored speed that is not offered counts as 1.0', () async {
      for (final stored in [3.0, 3, 'fast']) {
        SharedPreferences.setMockInitialValues({'tts_playback_speed': stored});
        expect(
          (await launch()).read(ttsPlaybackSpeedProvider),
          1.0,
          reason: '$stored',
        );
      }
    });
  });

  group('playback', () {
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

    Future<void> choose(double speed) =>
        h.container.read(ttsPlaybackSpeedProvider.notifier).set(speed);

    Future<void> start(String name) {
      h.open(name);
      return session.start(PlaybackHarness.textOf(name));
    }

    Future<void> sounding(int count) => waitUntil(
      () => h.players.isNotEmpty && h.player.played.length == count,
    );

    test('the first sentence already sounds at the stored speed', () async {
      await choose(1.5);
      await h.store('1_a');
      start('1_a').ignore();
      await sounding(1);
      expect(h.player.playedAt, [1.5]);
    });

    test('a change while playback is being prepared is not lost', () async {
      await h.store('1_a');
      start('1_a').ignore();
      await choose(2.0);
      await sounding(1);
      expect(h.player.playedAt, [2.0]);
    });

    test('a change reaches the sentence being played, once', () async {
      await h.store('1_a');
      start('1_a').ignore();
      await sounding(1);
      await choose(1.25);
      await pumpEventQueue();
      expect(h.player.speed, 1.25);
      expect(h.player.isPlaying, isTrue);
      expect(h.player.played, hasLength(1));
      expect(
        h.container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.playing,
      );
      expect(h.worker.loads, 0);
    });

    test('a change while paused starts nothing', () async {
      await h.store('1_a');
      start('1_a').ignore();
      await sounding(1);
      await session.pause();
      await choose(1.5);
      await pumpEventQueue();
      expect(h.player.isPlaying, isFalse);
      expect(
        h.container.read(ttsPlaybackStateProvider),
        TtsPlaybackState.paused,
      );
      await session.resume();
      expect(h.player.isPlaying, isTrue);
      expect(h.player.speed, 1.5);
    });

    test('a sentence generated meanwhile sounds at the speed too', () async {
      await choose(1.5);
      start('1_a').ignore();
      await sounding(1);
      h.player.finish();
      await sounding(2);
      expect(h.worker.spoken, ['1_a一。', '1_a二。']);
      expect(h.player.playedAt, [1.5, 1.5]);
    });

    test('holds as playback goes on and as the listener moves', () async {
      await h.container.read(ttsContinuousPlaybackProvider.notifier).set(true);
      for (final name in ['1_a', '2_b', '3_c']) {
        await h.store(name);
      }
      start('1_a').ignore();
      await sounding(1);
      await choose(1.75);
      h.player.finish();
      await sounding(2);
      h.player.finish();
      await sounding(3);
      expect(h.opened, '2_b.txt');
      await session.next();
      await sounding(4);
      expect(h.opened, '3_c.txt');
      await session.previous();
      await sounding(5);
      expect(h.opened, '2_b.txt');
      expect(h.player.playedAt, [1.0, 1.75, 1.75, 1.75, 1.75]);
    });

    test('the next playback uses the speed chosen in the last', () async {
      await h.store('1_a');
      final run = start('1_a');
      await sounding(1);
      await choose(1.5);
      await session.stop();
      await run;
      start('1_a').ignore();
      await waitUntil(() => h.players.length == 2);
      await sounding(1);
      expect(h.player.playedAt, [1.5]);
    });
  });
}
