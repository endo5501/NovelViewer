/// Abstraction for audio player to enable testing.
abstract class TtsAudioPlayer {
  Stream<TtsPlayerState> get playerStateStream;
  Future<void> setFilePath(String path);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();

  /// Plays at [speed] times the audio's own, at an unchanged pitch. Holds for
  /// every file set later, and neither starts nor stops anything.
  Future<void> setSpeed(double speed);
  Future<void> dispose();
}

/// Simple player state for TTS playback.
enum TtsPlayerState { playing, paused, completed, stopped }

/// What the system does to the app's audio.
enum SystemAudioEvent {
  /// Something else takes the audio, such as a call.
  interruptionBegan,

  /// It is over, and audio may go on.
  interruptionEndedMayResume,

  /// It is over, but audio is not to go on by itself.
  interruptionEnded,

  /// The headphones in use were unplugged.
  outputLost,
}
