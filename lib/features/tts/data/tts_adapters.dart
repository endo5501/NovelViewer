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
