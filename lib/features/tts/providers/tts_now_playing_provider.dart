import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';
import 'package:path/path.dart' as p;

import '../data/now_playing_center.dart';
import 'tts_audio_state_provider.dart';
import 'tts_playback_providers.dart';
import 'tts_playback_session.dart';
import 'tts_settings_providers.dart';

/// The system's now playing display, where the platform has one.
final nowPlayingCenterProvider = Provider<NowPlayingCenter>((ref) {
  return ref.watch(platformCapabilitiesProvider).nowPlayingControls
      ? MethodChannelNowPlayingCenter()
      : const NoNowPlayingCenter();
});

/// Keeps the now playing display in step with read-aloud playback, and turns
/// its commands into playback toggles and moves. Read once to start it.
///
/// Play and pause commands go through [ttsToggleRequestProvider], the path Ctrl+T takes, so
/// they act exactly as the in-app buttons do. A command that would start
/// playback, or that asks for the state already in force, is dropped: the
/// system keeps offering play after playback ends, and a toggle then would
/// start the episode again. Next and previous go to the playback session,
/// which ignores them when nothing plays.
final ttsNowPlayingProvider = Provider<void>((ref) {
  final center = ref.watch(nowPlayingCenterProvider);
  var shown = false;

  void sync() {
    final state = ref.read(ttsPlaybackStateProvider);
    final path = ref.read(activeStreamingFileProvider);
    if (state == TtsPlaybackState.stopped || path == null) {
      if (shown) {
        shown = false;
        center.clear();
      }
      return;
    }
    shown = true;
    center.update(
      title: ref.read(readingNovelTitleProvider) ?? p.basename(p.dirname(path)),
      episode: p.basenameWithoutExtension(path),
      playing: state != TtsPlaybackState.paused,
      speed: ref.read(ttsPlaybackSpeedProvider),
    );
  }

  ref.listen(ttsPlaybackStateProvider, (_, _) => sync());
  ref.listen(activeStreamingFileProvider, (_, _) => sync());
  ref.listen(ttsPlaybackSpeedProvider, (_, _) => sync());

  center.onCommand = (command) {
    if (ref.read(activeStreamingFileProvider) == null) return;
    switch (command) {
      case NowPlayingCommand.next:
        unawaited(ref.read(ttsPlaybackSessionProvider).next());
        return;
      case NowPlayingCommand.previous:
        unawaited(ref.read(ttsPlaybackSessionProvider).previous());
        return;
      case NowPlayingCommand.play ||
          NowPlayingCommand.pause ||
          NowPlayingCommand.toggle:
    }
    final running = switch (ref.read(ttsPlaybackStateProvider)) {
      TtsPlaybackState.playing || TtsPlaybackState.waiting => true,
      TtsPlaybackState.paused => false,
      TtsPlaybackState.stopped => null,
    };
    if (running == null) return;
    final wanted = switch (command) {
      NowPlayingCommand.play => !running,
      NowPlayingCommand.pause => running,
      _ => true,
    };
    if (wanted) ref.read(ttsToggleRequestProvider.notifier).request();
  };
  ref.onDispose(() {
    center.onCommand = null;
    if (shown) center.clear();
  });
});
