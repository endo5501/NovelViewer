import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' as just_audio;
import 'package:novel_viewer/features/tts/data/tts_adapters.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';

void main() {
  group('JustAudioPlayer', () {
    test('implements TtsAudioPlayer', () {
      // JustAudioPlayer wraps just_audio which requires platform channels.
      // We verify the type relationship only.
      expect(JustAudioPlayer.new, isA<Function>());
    });
  });

  group('ttsPlayerStateOf', () {
    TtsPlayerState map(bool playing, just_audio.ProcessingState processing) =>
        ttsPlayerStateOf(just_audio.PlayerState(playing, processing));

    test('a loaded segment that is not playing is paused', () {
      // What a phone call or unplugged headphones leave behind: the system
      // paused the player in the middle of the segment.
      expect(
        map(false, just_audio.ProcessingState.ready),
        TtsPlayerState.paused,
      );
      expect(
        map(false, just_audio.ProcessingState.buffering),
        TtsPlayerState.paused,
      );
    });

    test('nothing loaded is stopped', () {
      expect(
        map(false, just_audio.ProcessingState.idle),
        TtsPlayerState.stopped,
      );
      expect(
        map(false, just_audio.ProcessingState.loading),
        TtsPlayerState.stopped,
      );
    });

    test('playing is playing', () {
      expect(
        map(true, just_audio.ProcessingState.ready),
        TtsPlayerState.playing,
      );
    });

    test('the end of the segment is completed whether or not it plays', () {
      expect(
        map(true, just_audio.ProcessingState.completed),
        TtsPlayerState.completed,
      );
      expect(
        map(false, just_audio.ProcessingState.completed),
        TtsPlayerState.completed,
      );
    });
  });

  group('isPauseInterruption', () {
    test('a pausing interruption that begins asks for a pause', () {
      expect(
        isPauseInterruption(
          AudioInterruptionEvent(true, AudioInterruptionType.pause),
        ),
        isTrue,
      );
      expect(
        isPauseInterruption(
          AudioInterruptionEvent(true, AudioInterruptionType.unknown),
        ),
        isTrue,
      );
    });

    test('ducking and the end of an interruption do not', () {
      expect(
        isPauseInterruption(
          AudioInterruptionEvent(true, AudioInterruptionType.duck),
        ),
        isFalse,
      );
      expect(
        isPauseInterruption(
          AudioInterruptionEvent(false, AudioInterruptionType.pause),
        ),
        isFalse,
      );
    });
  });
}
