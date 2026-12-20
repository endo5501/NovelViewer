import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/noise_reducer.dart';

import 'signal_fixtures.dart';

const sr = 48000;

/// pause 0.5 s, speech 1.0 s, pause 0.5 s, speech 1.0 s, pause 0.5 s, with
/// [noiseDb] noise under all of it (none when null) and [lead] seconds of
/// digital silence first.
Float32List _reference({
  required double? noiseDb,
  double speechDb = -20,
  double lead = 0,
}) {
  final speech = concat([
    silence(seconds: 0.5, sampleRate: sr),
    speechTone(seconds: 1.0, sampleRate: sr, rmsDb: speechDb),
    silence(seconds: 0.5, sampleRate: sr),
    speechTone(seconds: 1.0, sampleRate: sr, rmsDb: speechDb, f0: 180),
    silence(seconds: 0.5, sampleRate: sr),
  ]);
  final body = noiseDb == null
      ? speech
      : mix(speech, whiteNoise(seconds: 3.5, sampleRate: sr, rmsDb: noiseDb));
  return concat([silence(seconds: lead, sampleRate: sr), body]);
}

int _s(double seconds) => samplesOf(seconds, sr);

/// The level of the middle pause, away from the speech on either side.
double _pauseDb(Float32List x, {double lead = 0}) =>
    rmsDb(x, start: _s(lead + 1.6), end: _s(lead + 1.9));

/// The level inside the first speech, away from its fades.
double _speechDb(Float32List x, {double lead = 0}) =>
    rmsDb(x, start: _s(lead + 0.6), end: _s(lead + 1.4));

void main() {
  group('reduceNoise', () {
    test('lowers noise in the pauses by at least 20 dB at strong', () {
      final input = _reference(noiseDb: -45);
      final result = reduceNoise(input, sampleRate: sr);
      expect(result.estimated, isTrue);
      expect(_pauseDb(input) - _pauseDb(result.audio), greaterThan(20));
    });

    test('keeps the speech level within 3 dB at strong', () {
      final input = _reference(noiseDb: -45);
      final result = reduceNoise(input, sampleRate: sr);
      expect(_speechDb(result.audio), closeTo(_speechDb(input), 3));
    });

    test('keeps the length of the reference', () {
      final input = _reference(noiseDb: -45);
      expect(reduceNoise(input, sampleRate: sr).audio.length, input.length);
    });

    test('leaves speech within 1 dB when the pauses are digital silence', () {
      final input = _reference(noiseDb: null);
      final result = reduceNoise(input, sampleRate: sr);
      expect(_speechDb(result.audio), closeTo(_speechDb(input), 1));
    });

    test('leaves speech within 1 dB when the pauses are 55 dB below it', () {
      final input = _reference(noiseDb: -75);
      final result = reduceNoise(input, sampleRate: sr);
      expect(_speechDb(result.audio), closeTo(_speechDb(input), 1));
    });

    test('removes less at weak than at strong', () {
      final input = _reference(noiseDb: -45);
      final weak = reduceNoise(
        input,
        sampleRate: sr,
        strength: NoiseReductionStrength.weak,
      );
      final medium = reduceNoise(
        input,
        sampleRate: sr,
        strength: NoiseReductionStrength.medium,
      );
      final strong = reduceNoise(input, sampleRate: sr);
      expect(_pauseDb(weak.audio), greaterThan(_pauseDb(medium.audio)));
      expect(_pauseDb(medium.audio), greaterThan(_pauseDb(strong.audio)));
    });

    test('does not take digital silence as the noise', () {
      const lead = 0.5;
      final input = _reference(noiseDb: -45, lead: lead);
      final result = reduceNoise(input, sampleRate: sr);
      expect(result.pauseNoiseDbBefore, closeTo(-45, 2));
      expect(
        _pauseDb(input, lead: lead) - _pauseDb(result.audio, lead: lead),
        greaterThan(20),
      );
      expect(
        _speechDb(result.audio, lead: lead),
        closeTo(_speechDb(input, lead: lead), 3),
      );
    });

    test('reports the pause noise before and after', () {
      final input = _reference(noiseDb: -45);
      final result = reduceNoise(input, sampleRate: sr);
      expect(result.pauseNoiseDbBefore, closeTo(-45, 2));
      expect(
        result.pauseNoiseDbAfter,
        lessThan(result.pauseNoiseDbBefore! - 20),
      );
    });

    test('does nothing and says so when there is no quiet part', () {
      final input = mix(
        speechTone(seconds: 3, sampleRate: sr, rmsDb: -20),
        whiteNoise(seconds: 3, sampleRate: sr, rmsDb: -30),
      );
      final result = reduceNoise(input, sampleRate: sr);
      expect(result.estimated, isFalse);
      expect(result.audio, same(input));
      expect(result.pauseNoiseDbBefore, isNull);
      expect(result.pauseNoiseDbAfter, isNull);
    });
  });
}
