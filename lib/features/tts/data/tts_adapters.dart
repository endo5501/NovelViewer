import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as just_audio;

import 'tts_playback_controller.dart';

/// Maps just_audio's player state to the simpler TTS one.
@visibleForTesting
TtsPlayerState ttsPlayerStateOf(just_audio.PlayerState state) {
  if (state.processingState == just_audio.ProcessingState.completed) {
    return TtsPlayerState.completed;
  }
  if (state.playing) {
    return TtsPlayerState.playing;
  }
  // A loaded segment that is not playing has been paused, by the app or by
  // the system (a phone call, unplugged headphones). Reporting it as stopped
  // hid the system's pauses from the controller.
  return switch (state.processingState) {
    just_audio.ProcessingState.ready ||
    just_audio.ProcessingState.buffering => TtsPlayerState.paused,
    _ => TtsPlayerState.stopped,
  };
}

/// Concrete [TtsAudioPlayer] that wraps [just_audio.AudioPlayer].
class JustAudioPlayer implements TtsAudioPlayer {
  final _player = just_audio.AudioPlayer();

  @override
  Stream<TtsPlayerState> get playerStateStream =>
      _player.playerStateStream.map(ttsPlayerStateOf);

  @override
  Future<void> setFilePath(String path) => _player.setFilePath(path);

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

/// Whether [event] asks for playback to pause.
@visibleForTesting
bool isPauseInterruption(AudioInterruptionEvent event) =>
    event.begin && event.type != AudioInterruptionType.duck;

/// The pauses the system asks for: an interruption such as a call, or the
/// headphones in use being unplugged. just_audio pauses a playing segment
/// for these itself; this also reports those that land between segments.
Stream<void> systemAudioPauseRequests() {
  final subscriptions = <StreamSubscription<void>>[];
  late final StreamController<void> controller;
  controller = StreamController<void>.broadcast(
    onListen: () async {
      final session = await AudioSession.instance;
      if (!controller.hasListener) return;
      subscriptions
        ..add(
          session.becomingNoisyEventStream.listen((_) => controller.add(null)),
        )
        ..add(
          session.interruptionEventStream
              .where(isPauseInterruption)
              .listen((_) => controller.add(null)),
        );
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
      subscriptions.clear();
    },
  );
  return controller.stream;
}
