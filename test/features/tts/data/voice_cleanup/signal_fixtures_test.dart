import 'package:flutter_test/flutter_test.dart';

import 'signal_fixtures.dart';

void main() {
  const sr = 48000;

  group('signal fixtures', () {
    test('white noise has the RMS level asked for', () {
      final noise = whiteNoise(seconds: 1, sampleRate: sr, rmsDb: -50);
      expect(noise.length, sr);
      expect(rmsDb(noise), closeTo(-50, 0.5));
    });

    test('white noise is the same for the same seed', () {
      final a = whiteNoise(seconds: 0.1, sampleRate: sr, rmsDb: -40, seed: 3);
      final b = whiteNoise(seconds: 0.1, sampleRate: sr, rmsDb: -40, seed: 3);
      expect(a, b);
    });

    test('speech has the RMS level asked for, measured inside its body', () {
      final speech = speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20);
      expect(speech.length, sr ~/ 2);
      final body = samplesOf(0.05, sr);
      expect(
        rmsDb(speech, start: body, end: speech.length - body),
        closeTo(-20, 0.5),
      );
    });

    test('speech fades in and out', () {
      final speech = speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20);
      expect(speech.first.abs(), lessThan(1e-3));
      expect(speech.last.abs(), lessThan(1e-3));
    });

    test('a click lasts the length asked for and is loud', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.3);
      expect(pulse.length, samplesOf(0.002, sr));
      expect(peakOf(pulse), closeTo(0.3, 1e-6));
    });

    test('mixing speech and noise gives the SNR asked for', () {
      final speech = speechTone(seconds: 1, sampleRate: sr, rmsDb: -20);
      final noise = whiteNoise(seconds: 1, sampleRate: sr, rmsDb: -45);
      final mixed = mix(speech, noise);
      final body = samplesOf(0.1, sr);
      final snr = rmsDb(mixed, start: body, end: sr - body) - rmsDb(noise);
      expect(snr, closeTo(25, 0.6));
    });

    test('concat joins pieces in order', () {
      final joined = concat([
        silence(seconds: 0.01, sampleRate: sr),
        click(sampleRate: sr, ms: 2, peak: 0.5),
      ]);
      expect(joined.length, samplesOf(0.01, sr) + samplesOf(0.002, sr));
      expect(rmsDb(joined, end: samplesOf(0.01, sr)), lessThan(-200));
    });

    test('rmsDb of digital silence is very low, not NaN', () {
      final s = silence(seconds: 0.1, sampleRate: sr);
      expect(rmsDb(s).isNaN, isFalse);
      expect(rmsDb(s), lessThan(-200));
    });
  });
}
