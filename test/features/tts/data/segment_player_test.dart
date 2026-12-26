import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/segment_player.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';

/// Records every method call so tests can assert call order and counts.
class _RecordingAudioPlayer implements TtsAudioPlayer {
  final _stateController = StreamController<TtsPlayerState>.broadcast();
  final calls = <String>[];

  void emit(TtsPlayerState state) => _stateController.add(state);

  bool isDisposed = false;
  bool autoComplete = false;

  @override
  Stream<TtsPlayerState> get playerStateStream {
    calls.add('listen');
    return _stateController.stream;
  }

  @override
  Future<void> setFilePath(String path) async {
    calls.add('setFilePath:$path');
  }

  @override
  Future<void> play() async {
    calls.add('play');
    if (autoComplete) {
      Future.microtask(() {
        if (!_stateController.isClosed) {
          _stateController.add(TtsPlayerState.completed);
        }
      });
    }
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
  }

  @override
  Future<void> setSpeed(double speed) async {
    calls.add('setSpeed:$speed');
  }

  @override
  Future<void> stop() async {
    calls.add('stop');
  }

  @override
  Future<void> dispose() async {
    calls.add('dispose');
    isDisposed = true;
    await _stateController.close();
  }

  void completeNow() {
    _stateController.add(TtsPlayerState.completed);
  }
}

/// Answers each `play()` only when a test does.
class _LateErrorPlayer extends _RecordingAudioPlayer {
  final plays = <Completer<void>>[];

  @override
  Future<void> play() {
    plays.add(Completer());
    return plays.last.future;
  }
}

class _ThrowingPlayer extends _RecordingAudioPlayer {
  @override
  Future<void> play() async {
    calls.add('play');
    throw StateError('play failed');
  }
}

class _FixedSpeedPlayer extends _RecordingAudioPlayer {
  @override
  Future<void> setSpeed(double speed) async => throw StateError('no speeds');
}

void main() {
  group('SegmentPlayer.setSpeed', () {
    late _RecordingAudioPlayer player;
    late SegmentPlayer segmentPlayer;

    setUp(() {
      player = _RecordingAudioPlayer();
      segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: const Duration(milliseconds: 50),
      );
    });

    /// What the player is asked for during [setSpeed] and right after.
    Future<List<String>> callsMade(double speed) async {
      final before = player.calls.length;
      await segmentPlayer.setSpeed(speed);
      await pumpEventQueue();
      return player.calls.sublist(before);
    }

    test('in the middle of a segment changes the speed alone', () async {
      final playing = segmentPlayer.playSegment('/tmp/a.wav', isLast: true);
      await pumpEventQueue();
      expect(await callsMade(1.5), ['setSpeed:1.5']);
      expect(segmentPlayer.isMidSegment, isTrue);
      player.completeNow();
      await playing;
    });

    test('while paused does not start the segment', () async {
      final playing = segmentPlayer.playSegment('/tmp/a.wav', isLast: true);
      await pumpEventQueue();
      await segmentPlayer.pause();
      expect(await callsMade(1.5), ['setSpeed:1.5']);
      await segmentPlayer.stop();
      await playing;
    });

    test('after a segment has finished does not sound it again', () async {
      final playing = segmentPlayer.playSegment('/tmp/a.wav', isLast: false);
      await pumpEventQueue();
      player.completeNow();
      await pumpEventQueue();
      expect(segmentPlayer.isMidSegment, isFalse);
      expect(await callsMade(1.5), ['setSpeed:1.5']);
      await playing;
      expect(player.calls.where((c) => c == 'play'), hasLength(1));
    });

    test('is ignored once stopped or disposed', () async {
      await segmentPlayer.stop();
      expect(await callsMade(1.5), isEmpty);

      player = _RecordingAudioPlayer();
      segmentPlayer = SegmentPlayer(player: player);
      await segmentPlayer.dispose();
      expect(await callsMade(1.5), isEmpty);
    });

    test('a player that refuses it plays on', () async {
      player = _FixedSpeedPlayer();
      segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: Duration.zero,
      );
      final playing = segmentPlayer.playSegment('/tmp/a.wav', isLast: true);
      await pumpEventQueue();
      await segmentPlayer.setSpeed(1.5);
      expect(segmentPlayer.isMidSegment, isTrue);
      player.completeNow();
      await playing;
    });
  });

  group('SegmentPlayer.playSegment', () {
    test(
      'setFilePath is called BEFORE listening to playerStateStream',
      () async {
        final player = _RecordingAudioPlayer()..autoComplete = true;
        final segmentPlayer = SegmentPlayer(
          player: player,
          bufferDrainDelay: Duration.zero,
        );

        await segmentPlayer.playSegment('/tmp/seg.wav', isLast: true);

        final setFilePathIdx = player.calls.indexOf('setFilePath:/tmp/seg.wav');
        final listenIdx = player.calls.indexOf('listen');
        expect(setFilePathIdx >= 0, isTrue);
        expect(listenIdx >= 0, isTrue);
        expect(
          setFilePathIdx,
          lessThan(listenIdx),
          reason:
              'setFilePath must come BEFORE listen so the BehaviorSubject '
              "doesn't replay a stale 'completed' state",
        );
      },
    );

    test(
      'play() is fire-and-forget; completion comes via the state stream',
      () async {
        final player = _RecordingAudioPlayer();
        final segmentPlayer = SegmentPlayer(
          player: player,
          bufferDrainDelay: Duration.zero,
        );

        final future = segmentPlayer.playSegment('/tmp/a.wav', isLast: false);
        // Without a completed event, the future should not resolve.
        var resolved = false;
        future.then((_) => resolved = true);
        await Future.delayed(Duration.zero);
        await Future.delayed(Duration.zero);
        expect(resolved, isFalse);
        expect(player.calls.contains('play'), isTrue);

        // Emit completed and the future should resolve.
        player.completeNow();
        await future;
        expect(resolved, isTrue);
      },
    );

    test('intermediate segment calls pause(), never stop()', () async {
      final player = _RecordingAudioPlayer()..autoComplete = true;
      final segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: Duration.zero,
      );

      await segmentPlayer.playSegment('/tmp/a.wav', isLast: false);

      expect(
        player.calls.contains('pause'),
        isTrue,
        reason: 'intermediate segment must pause to reset playing flag',
      );
      expect(
        player.calls.contains('stop'),
        isFalse,
        reason: 'stop() destroys the platform player and kills WASAPI buffer',
      );
    });

    test('last segment does not call pause() (no follow-up play)', () async {
      final player = _RecordingAudioPlayer()..autoComplete = true;
      final segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: Duration.zero,
      );

      await segmentPlayer.playSegment('/tmp/a.wav', isLast: true);

      expect(
        player.calls.contains('pause'),
        isFalse,
        reason: 'last segment does not need to reset playing flag',
      );
    });

    test('isLast: true waits for bufferDrainDelay before resolving', () async {
      final player = _RecordingAudioPlayer()..autoComplete = true;
      const delay = Duration(milliseconds: 100);
      final segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: delay,
      );

      final stopwatch = Stopwatch()..start();
      await segmentPlayer.playSegment('/tmp/last.wav', isLast: true);
      stopwatch.stop();

      expect(
        stopwatch.elapsed,
        greaterThanOrEqualTo(delay),
        reason: 'last segment should wait for the audio output device to drain',
      );
    });

    test(
      'Duration.zero applies to both intermediate and last segments',
      () async {
        final player = _RecordingAudioPlayer()..autoComplete = true;
        final segmentPlayer = SegmentPlayer(
          player: player,
          bufferDrainDelay: Duration.zero,
        );

        final stopwatch = Stopwatch()..start();
        await segmentPlayer.playSegment('/tmp/a.wav', isLast: false);
        await segmentPlayer.playSegment('/tmp/b.wav', isLast: true);
        stopwatch.stop();

        expect(
          stopwatch.elapsedMilliseconds,
          lessThan(50),
          reason: 'Duration.zero must short-circuit the drain in tests',
        );
      },
    );

    test('stop() during pending drain skips the delay', () async {
      final player = _RecordingAudioPlayer()..autoComplete = true;
      final segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: const Duration(seconds: 5),
      );

      final future = segmentPlayer.playSegment('/tmp/a.wav', isLast: true);
      // Wait long enough for play->completed->drain to start.
      await Future.delayed(const Duration(milliseconds: 50));

      final stopwatch = Stopwatch()..start();
      await segmentPlayer.stop();
      await future;
      stopwatch.stop();

      expect(
        stopwatch.elapsed,
        lessThan(const Duration(seconds: 4)),
        reason: 'stop() should skip the pending drain delay',
      );
    });

    test('playSegment surfaces a play() error as a Future error', () async {
      final player = _ThrowingPlayer();
      final segmentPlayer = SegmentPlayer(
        player: player,
        bufferDrainDelay: Duration.zero,
      );

      expect(
        () => segmentPlayer.playSegment('/tmp/a.wav', isLast: false),
        throwsA(isA<StateError>()),
      );
    });

    group('skip', () {
      late _RecordingAudioPlayer player;
      late SegmentPlayer segmentPlayer;
      late List<String> system;

      setUp(() {
        player = _RecordingAudioPlayer();
        system = [];
        segmentPlayer =
            SegmentPlayer(
                player: player,
                bufferDrainDelay: const Duration(seconds: 5),
              )
              ..onSystemPause = (() => system.add('pause'))
              ..onSystemResume = (() => system.add('resume'));
      });

      Future<void> turn() =>
          Future<void>.delayed(const Duration(milliseconds: 5));

      Future<void> endsAtOnce(Future<void> playing) =>
          playing.timeout(const Duration(seconds: 1));

      test('ends the segment without the drain, as no system pause', () async {
        final playing = segmentPlayer.playSegment('/a.wav', isLast: false);
        await turn();
        player.emit(TtsPlayerState.playing);
        await segmentPlayer.skip();
        player.emit(TtsPlayerState.paused);
        await endsAtOnce(playing);
        expect(player.calls, contains('pause'));
        expect(system, isEmpty);
      });

      test('a late error of the segment left does not end the next', () async {
        final slow = _LateErrorPlayer();
        final segments = SegmentPlayer(
          player: slow,
          bufferDrainDelay: Duration.zero,
        );
        final first = segments.playSegment('/a.wav', isLast: false);
        await turn();
        await segments.skip();
        await first;
        await segments.settle();
        segments.endSkip();

        var ended = false;
        final second = segments
            .playSegment('/b.wav', isLast: false)
            .whenComplete(() => ended = true);
        await turn();
        slow.plays.first.completeError(StateError('late'));
        await turn();
        expect(ended, isFalse);
        slow.emit(TtsPlayerState.completed);
        await second;
      });

      test('ends a drain that is pending', () async {
        final playing = segmentPlayer.playSegment('/a.wav', isLast: true);
        await turn();
        player.emit(TtsPlayerState.completed);
        await turn();
        await segmentPlayer.skip();
        await endsAtOnce(playing);
      });

      test('a segment asked for before the skip ends does not sound', () async {
        await segmentPlayer.skip();
        await endsAtOnce(segmentPlayer.playSegment('/a.wav', isLast: false));
        expect(player.calls, isNot(contains('play')));

        await segmentPlayer.settle();
        segmentPlayer.endSkip();
        final playing = segmentPlayer.playSegment('/b.wav', isLast: false);
        await turn();
        expect(player.calls, contains('play'));
        await segmentPlayer.stop();
        await playing;
      });

      test('stops a player the system paused, so that the end of the '
          'interruption does not sound the segment again', () async {
        final playing = segmentPlayer.playSegment('/a.wav', isLast: false);
        await turn();
        player.emit(TtsPlayerState.playing);
        player.emit(TtsPlayerState.paused);
        await turn();
        expect(system, ['pause']);
        await segmentPlayer.skip();
        await endsAtOnce(playing);
        expect(player.calls, contains('stop'));
      });
    });
  });
}
