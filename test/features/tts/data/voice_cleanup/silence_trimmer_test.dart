import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/silence_trimmer.dart';

import 'signal_fixtures.dart';

const sr = 48000;

int _s(double seconds) => samplesOf(seconds, sr);

void main() {
  group('trimSilence', () {
    // 1.0 s silence, 0.5 s speech, 0.5 s pause, 0.5 s speech, 0.8 s silence,
    // with room tone at -70 dBFS throughout.
    final input = mix(
      concat([
        silence(seconds: 1.0, sampleRate: sr),
        speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20),
        silence(seconds: 0.5, sampleRate: sr),
        speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20),
        silence(seconds: 0.8, sampleRate: sr),
      ]),
      whiteNoise(seconds: 3.3, sampleRate: sr, rmsDb: -70),
    );

    test('cuts the silence at both ends to a 0.1 s margin', () {
      final out = trimSilence(input, sampleRate: sr);
      expect(out.length, closeTo(_s(0.1 + 1.5 + 0.1), _s(0.02)));
    });

    test('keeps the speech where it was relative to the cut', () {
      final out = trimSilence(input, sampleRate: sr);
      // The first speech's body sits about 0.1 s into the result.
      expect(rmsDb(out, start: _s(0.15), end: _s(0.5)), closeTo(-20, 1));
    });

    test('keeps a pause inside the reference', () {
      final out = trimSilence(input, sampleRate: sr);
      // The inner pause runs from about 0.6 s to 1.1 s of the result.
      expect(rmsDb(out, start: _s(0.7), end: _s(1.0)), closeTo(-70, 2));
    });

    test('fades in and out at the new ends', () {
      final out = trimSilence(input, sampleRate: sr);
      expect(out.first, 0);
      expect(out.last, 0);
      expect(
        rmsDb(out, end: _s(0.003)),
        lessThan(rmsDb(out, start: _s(0.02), end: _s(0.05)) - 3),
      );
    });

    test('leaves a reference with short silence at its ends as it is', () {
      final tight = mix(
        concat([
          silence(seconds: 0.05, sampleRate: sr),
          speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20),
          silence(seconds: 0.05, sampleRate: sr),
        ]),
        whiteNoise(seconds: 0.6, sampleRate: sr, rmsDb: -70),
      );
      expect(trimSilence(tight, sampleRate: sr), same(tight));
    });

    test('leaves a reference with no sound as it is', () {
      final quiet = silence(seconds: 1, sampleRate: sr);
      expect(trimSilence(quiet, sampleRate: sr), same(quiet));
    });

    test('keeps a sound in the last part-frame of the reference', () {
      // 0.5 s speech, 1.0 s silence, then a 5 ms burst at the very end: the
      // burst lies in a frame shorter than 10 ms.
      final x = mix(
        concat([
          speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20),
          silence(seconds: 1.0, sampleRate: sr),
          click(sampleRate: sr, ms: 5, peak: 0.3),
        ]),
        whiteNoise(seconds: 1.505, sampleRate: sr, rmsDb: -70),
      );
      final out = trimSilence(x, sampleRate: sr);
      expect(out.length, x.length);
    });

    test('trims a reference whose speech is a small part of it', () {
      // 1.0 s silence, 0.1 s speech, 0.8 s silence: fewer than a tenth of
      // the frames hold speech.
      final x = mix(
        concat([
          silence(seconds: 1.0, sampleRate: sr),
          speechTone(seconds: 0.1, sampleRate: sr, rmsDb: -20),
          silence(seconds: 0.8, sampleRate: sr),
        ]),
        whiteNoise(seconds: 1.9, sampleRate: sr, rmsDb: -70),
      );
      final out = trimSilence(x, sampleRate: sr);
      expect(out.length, closeTo(_s(0.1 + 0.1 + 0.1), _s(0.02)));
    });
  });
}
