import 'dart:async';

import 'package:logging/logging.dart';

import 'tts_playback_controller.dart';

/// Plays one TTS segment via the underlying [TtsAudioPlayer].
///
/// **Order is load-bearing — do not "simplify" without reading this:**
/// 1. `setFilePath()` is called BEFORE `playerStateStream.listen()`. The
///    stream is a `BehaviorSubject` that replays the last `completed` state
///    — listening first would immediately fire and skip the next segment.
///    `setFilePath` resets `processingState` to `ready`, which is what we
///    want to observe.
/// 2. `play()` is fire-and-forget (`unawaited` + `catchError`). Completion is
///    signalled by `playerStateStream`, **not** by awaiting `play()`.
/// 3. After `completed`, we call `pause()` rather than `stop()` for
///    intermediate segments. `stop()` destroys the platform player
///    (MediaKitPlayer) and kills any audio still in the WASAPI output buffer
///    — the tail of the current segment would be cut off.
/// 4. On the LAST segment we wait [bufferDrainDelay] before returning so the
///    OS has time to drain its output buffer (otherwise the tail of the
///    audio is lost). This delay also runs between intermediate segments,
///    but the drain is shorter / less noticeable; a single value covers both.
class SegmentPlayer {
  SegmentPlayer({
    required TtsAudioPlayer player,
    this.bufferDrainDelay = const Duration(milliseconds: 500),
  }) : _player = player;

  static final _log = Logger('tts.segment_player');

  final TtsAudioPlayer _player;
  final Duration bufferDrainDelay;

  /// Called when the segment being played stops sounding without [pause] or
  /// [stop] having asked for it: the system paused the player (a call,
  /// unplugged headphones) or it could not start.
  void Function()? onSystemPause;

  /// Called when the system starts a segment it paused again, without
  /// [resume] having asked for it.
  void Function()? onSystemResume;

  /// True from [pause] until [resume], so the player's own report of the
  /// pause is not taken for one made by the system.
  bool _pauseRequested = false;

  /// True while the segment being played is held by a pause the system made.
  bool _systemPaused = false;

  /// Set by [skip] until [endSkip].
  bool _skipped = false;
  Future<void>? _skipping;

  bool _stopped = false;
  Completer<void>? _activeDrainSignal;
  Completer<void>? _activePlayCompleter;

  /// Plays [filePath] and resolves once the segment has finished playing
  /// AND the audio output buffer has drained. Throws if the underlying
  /// player throws synchronously or via `play().catchError`.
  Future<void> playSegment(String filePath, {required bool isLast}) async {
    if (_stopped || _skipped) return;

    // (1) setFilePath BEFORE listen — see class doc.
    await _player.setFilePath(filePath);
    if (_skipped) return;

    final playCompleter = Completer<void>();
    _activePlayCompleter = playCompleter;
    // Pauses and resumes are judged only once this segment has been heard
    // playing: the stream first replays the state left by `setFilePath`.
    var started = false;
    _systemPaused = false;
    late StreamSubscription<TtsPlayerState> sub;
    sub = _player.playerStateStream.listen((state) {
      switch (state) {
        case TtsPlayerState.completed:
          if (!playCompleter.isCompleted) playCompleter.complete();
        case TtsPlayerState.playing:
          started = true;
          if (_systemPaused && !_pauseRequested && !_skipped) {
            _systemPaused = false;
            onSystemResume?.call();
          }
        case TtsPlayerState.paused:
          if (started &&
              !_systemPaused &&
              !_pauseRequested &&
              !_skipped &&
              !_stopped) {
            _systemPaused = true;
            onSystemPause?.call();
          }
        case TtsPlayerState.stopped:
          break;
      }
    });

    // (2) Fire-and-forget play. A pause that landed while the file loaded
    //     holds the segment instead; [resume] starts it.
    if (!_pauseRequested) _startPlaying();

    try {
      await playCompleter.future;
    } finally {
      _activePlayCompleter = null;
      await sub.cancel();
    }

    if (_skipped) return;

    // (4) Drain delay — abortable via stop() and skip().
    if (bufferDrainDelay > Duration.zero) {
      final drainSignal = Completer<void>();
      _activeDrainSignal = drainSignal;
      try {
        await Future.any([
          Future<void>.delayed(bufferDrainDelay),
          drainSignal.future,
        ]);
      } finally {
        _activeDrainSignal = null;
      }
    }

    if (_stopped || _skipped) return;

    // (3) pause() between segments — NOT stop().
    if (!isLast) {
      await _player.pause();
    }
  }

  /// Readies the player for more after a segment played as the last one,
  /// which leaves the player running: `play()` does nothing on a player that
  /// already plays.
  Future<void> settle() async {
    await _skipping;
    await _player.pause();
  }

  /// Lets segments play again after a [skip]. Not part of [settle]: a skip
  /// may land after that, and must hold until its own move is taken up.
  void endSkip() => _skipped = false;

  /// Leaves the current segment at once, and any other asked for before
  /// [endSkip], for a move to another place. A [pause] stays in force.
  Future<void> skip() => _skipping = _skip();

  Future<void> _skip() async {
    _skipped = true;
    final interrupted = _systemPaused;
    _systemPaused = false;
    _releasePending();
    // just_audio plays on by itself at the end of an interruption, even after
    // a pause made meanwhile. Only a stop makes it forget the segment.
    await (interrupted ? _player.stop() : _player.pause());
  }

  /// Interrupts the current segment without permanently disabling this
  /// player. Skips any pending drain delay. After [interrupt], a fresh
  /// [playSegment] call still works — use this for "user pressed stop, but
  /// might press play again" flows (e.g. the TTS edit dialog).
  Future<void> interrupt() async {
    _releasePending();
    await _player.stop();
  }

  /// Terminal stop: same as [interrupt] but also marks this player as
  /// stopped, so subsequent [playSegment] calls return immediately. Pair
  /// with [dispose] for full teardown.
  Future<void> stop() async {
    _stopped = true;
    await interrupt();
  }

  /// Whether a segment is between its `play()` and its completion, so that
  /// [resume] would continue it. False in the drain delay and between
  /// segments, where resuming the player would sound the finished segment
  /// again.
  bool get isMidSegment => _activePlayCompleter != null;

  /// Pauses the underlying player. Use this for "pause/resume" semantics
  /// driven by the user; for the inter-segment drain handling, see [playSegment].
  Future<void> pause() {
    _pauseRequested = true;
    return _player.pause();
  }

  /// Keeps the next segment from starting until [resume], without touching
  /// the player: for a pause that lands while nothing is sounding.
  void holdNextSegment() => _pauseRequested = true;

  /// Resumes the underlying player after [pause], or after a pause made by
  /// the system. Returns once playback is asked for: the player's own
  /// `play()` completes only when playback pauses or ends.
  Future<void> resume() async {
    _pauseRequested = false;
    _startPlaying();
  }

  /// Starts the player without waiting for it, and routes a failure to the
  /// segment being played so [playSegment] reports it.
  void _startPlaying() {
    // Taken now: by the time an error arrives, another segment may play.
    final play = _activePlayCompleter;
    unawaited(
      _player.play().catchError((Object e, StackTrace st) {
        if (play != null && !play.isCompleted) play.completeError(e, st);
      }),
    );
  }

  /// Plays at [speed] from here on, the current segment included. Neither
  /// starts nor stops anything, so it is safe at any time.
  Future<void> setSpeed(double speed) async {
    if (_stopped) return;
    try {
      await _player.setSpeed(speed);
    } catch (e, st) {
      // Reading on at the old speed is better than not reading on.
      _log.warning('Could not change the playback speed', e, st);
    }
  }

  /// Forgets a [pause] that will not be followed by [resume] on this
  /// segment, because the next one starts afresh.
  void clearPauseRequest() => _pauseRequested = false;

  Future<void> dispose() async {
    _stopped = true;
    _releasePending();
    await _player.dispose();
  }

  void _releasePending() {
    final drain = _activeDrainSignal;
    if (drain != null && !drain.isCompleted) {
      drain.complete();
    }
    _activeDrainSignal = null;
    final play = _activePlayCompleter;
    if (play != null && !play.isCompleted) {
      play.complete();
    }
    _activePlayCompleter = null;
  }
}
