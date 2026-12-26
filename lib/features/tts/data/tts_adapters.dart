import 'dart:async';
import 'dart:io' show Platform;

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

/// What [event] means for playback, or null for one that does not pause it.
@visibleForTesting
SystemAudioEvent? systemAudioEventOf(AudioInterruptionEvent event) => switch ((
  event.begin,
  event.type,
)) {
  (_, AudioInterruptionType.duck) => null,
  (true, _) => SystemAudioEvent.interruptionBegan,
  (false, AudioInterruptionType.pause) =>
    SystemAudioEvent.interruptionEndedMayResume,
  (false, AudioInterruptionType.unknown) => SystemAudioEvent.interruptionEnded,
};

/// Trial for design D8 of tts-continuous-playback, removed once it is decided:
/// whether a navigation prompt should pause the reading on iOS rather than
/// sound over it. `scripts/build_app.sh ios --dart-define=TTS_SPOKEN_AUDIO=true`
const _spokenAudioTrial = bool.fromEnvironment('TTS_SPOKEN_AUDIO');

/// Interruptions such as a call, and the headphones in use being unplugged.
/// just_audio answers these itself for a segment that is playing; this also
/// reports those that land between segments.
Stream<SystemAudioEvent> systemAudioEvents() {
  final subscriptions = <StreamSubscription<void>>[];
  late final StreamController<SystemAudioEvent> controller;
  controller = StreamController<SystemAudioEvent>.broadcast(
    onListen: () async {
      final session = await AudioSession.instance;
      if (_spokenAudioTrial && Platform.isIOS) {
        await session.configure(const AudioSessionConfiguration.speech());
      }
      if (!controller.hasListener) return;
      subscriptions
        ..add(
          session.becomingNoisyEventStream.listen(
            (_) => controller.add(SystemAudioEvent.outputLost),
          ),
        )
        ..add(
          session.interruptionEventStream.listen((event) {
            final meaning = systemAudioEventOf(event);
            if (meaning != null) controller.add(meaning);
          }),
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
