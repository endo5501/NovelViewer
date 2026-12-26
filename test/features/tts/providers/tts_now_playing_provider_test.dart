import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/features/tts/data/now_playing_center.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_now_playing_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

class _FakeCenter implements NowPlayingCenter {
  final shown = <({String title, String episode, bool playing})>[];
  int clears = 0;
  void Function(NowPlayingCommand command)? handler;

  @override
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
  }) async => shown.add((title: title, episode: episode, playing: playing));

  @override
  Future<void> clear() async => clears++;

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) =>
      this.handler = handler;
}

void main() {
  late _FakeCenter center;
  late ProviderContainer container;

  ProviderContainer build({String? title = '小説の題名'}) {
    final c = ProviderContainer(
      overrides: [
        nowPlayingCenterProvider.overrideWithValue(center),
        readingNovelTitleProvider.overrideWithValue(title),
      ],
    );
    addTearDown(c.dispose);
    c.read(ttsNowPlayingProvider);
    return c;
  }

  void startPlaying(String path) {
    container.read(activeStreamingFileProvider.notifier).set(path);
    container
        .read(ttsPlaybackStateProvider.notifier)
        .set(TtsPlaybackState.playing);
  }

  void setState(TtsPlaybackState state) =>
      container.read(ttsPlaybackStateProvider.notifier).set(state);

  setUp(() {
    center = _FakeCenter();
    container = build();
  });

  group('display', () {
    test('playing shows the novel and the episode without its extension', () {
      startPlaying('/lib/novel/001_第1話.txt');

      expect(center.shown.last, (
        title: '小説の題名',
        episode: '001_第1話',
        playing: true,
      ));
    });

    test('pause and resume are reflected', () {
      startPlaying('/lib/novel/001_第1話.txt');
      setState(TtsPlaybackState.paused);
      expect(center.shown.last.playing, isFalse);

      setState(TtsPlaybackState.playing);
      expect(center.shown.last.playing, isTrue);
    });

    test('waiting for a segment still shows as playing', () {
      startPlaying('/lib/novel/001_第1話.txt');
      setState(TtsPlaybackState.waiting);
      expect(center.shown.last.playing, isTrue);
    });

    test('stop removes the display', () {
      startPlaying('/lib/novel/001_第1話.txt');
      setState(TtsPlaybackState.stopped);
      expect(center.clears, 1);
    });

    test('a novel without a title is shown by its folder name', () {
      container = build(title: null);
      startPlaying('/lib/novel_folder/001_第1話.txt');
      expect(center.shown.last.title, 'novel_folder');
    });

    test('nothing is shown when no playback is active', () {
      setState(TtsPlaybackState.playing);
      expect(center.shown, isEmpty);
    });
  });

  group('commands', () {
    int toggles() => container.read(ttsToggleRequestProvider);

    test('pause and play toggle a playback that is running', () {
      startPlaying('/lib/novel/001.txt');
      center.handler!(NowPlayingCommand.pause);
      expect(toggles(), 1);

      setState(TtsPlaybackState.paused);
      center.handler!(NowPlayingCommand.play);
      expect(toggles(), 2);

      center.handler!(NowPlayingCommand.toggle);
      expect(toggles(), 3);
    });

    test('a command that matches the current state does nothing', () {
      startPlaying('/lib/novel/001.txt');
      center.handler!(NowPlayingCommand.play);

      setState(TtsPlaybackState.paused);
      center.handler!(NowPlayingCommand.pause);

      expect(toggles(), 0);
    });

    test('a command after playback has stopped starts nothing', () {
      startPlaying('/lib/novel/001.txt');
      setState(TtsPlaybackState.stopped);
      container.read(activeStreamingFileProvider.notifier).set(null);

      for (final command in NowPlayingCommand.values) {
        center.handler!(command);
      }
      expect(toggles(), 0);
    });
  });

  group('nowPlayingCenterProvider', () {
    NowPlayingCenter centerOn({required bool isIOS}) {
      final c = ProviderContainer(
        overrides: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: !isIOS),
          ),
        ],
      );
      addTearDown(c.dispose);
      return c.read(nowPlayingCenterProvider);
    }

    test('iOS talks to the host', () {
      expect(centerOn(isIOS: true), isA<MethodChannelNowPlayingCenter>());
    });

    test('the desktop has no display', () {
      expect(centerOn(isIOS: false), isA<NoNowPlayingCenter>());
    });
  });
}
