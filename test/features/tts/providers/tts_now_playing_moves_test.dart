import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/now_playing_center.dart';
import 'package:novel_viewer/features/tts/providers/tts_now_playing_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

class _FakeCenter implements NowPlayingCenter {
  final log = <String>[];
  void Function(NowPlayingCommand command)? handler;

  @override
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
    required double speed,
  }) async => log.add('$episode ${playing ? 'playing' : 'paused'}');

  @override
  Future<void> clear() async => log.add('clear');

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) =>
      this.handler = handler;
}

/// The lock screen's display and commands against a real playback session.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlaybackHarness h;
  late _FakeCenter center;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    center = _FakeCenter();
    h = await PlaybackHarness.create();
    h.container = ProviderContainer(
      overrides: [
        ...h.overrides,
        nowPlayingCenterProvider.overrideWithValue(center),
      ],
    );
    h.container.read(ttsNowPlayingProvider);
    for (final name in ['1_a', '2_b', '3_c']) {
      await h.store(name);
    }
  });

  tearDown(() async {
    await h.container.read(ttsPlaybackSessionProvider).stop();
    await h.dispose();
  });

  void start(String name) {
    h.open(name);
    h.container
        .read(ttsPlaybackSessionProvider)
        .start(PlaybackHarness.textOf(name))
        .ignore();
  }

  Future<void> sounding(int count) =>
      waitUntil(() => h.players.isNotEmpty && h.player.played.length == count);

  test('next and previous move between the episodes', () async {
    start('1_a');
    await sounding(1);
    center.handler!(NowPlayingCommand.next);
    await sounding(2);
    expect(h.opened, '2_b.txt');
    expect(center.log.last, '2_b playing');

    center.handler!(NowPlayingCommand.previous);
    await sounding(3);
    expect(h.opened, '1_a.txt');
    expect(center.log, isNot(contains('clear')));
  });

  test('the display stays as playback goes on by itself', () async {
    await h.container.read(ttsContinuousPlaybackProvider.notifier).set(true);
    start('1_a');
    for (var i = 1; i <= 2; i++) {
      await sounding(i);
      h.player.finish();
    }
    await sounding(3);
    expect(center.log.first, startsWith('1_a'));
    expect(center.log.last, '2_b playing');
    expect(center.log, isNot(contains('clear')));
  });

  test('a paused move shows the other episode as paused', () async {
    start('1_a');
    await sounding(1);
    await h.container.read(ttsPlaybackSessionProvider).pause();
    center.handler!(NowPlayingCommand.next);
    await waitUntil(() => h.opened == '2_b.txt');
    expect(center.log.last, '2_b paused');
  });

  test('commands after playback has stopped do nothing', () async {
    start('1_a');
    await sounding(1);
    await h.container.read(ttsPlaybackSessionProvider).stop();
    expect(center.log.last, 'clear');
    center.handler!(NowPlayingCommand.next);
    center.handler!(NowPlayingCommand.previous);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(h.opened, '1_a.txt');
    expect(h.players, hasLength(1));
  });
}
