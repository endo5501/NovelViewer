import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/stft.dart';

import 'signal_fixtures.dart';

void main() {
  const sr = 48000;
  const stft = Stft(size: 1024, hop: 256);

  group('Stft', () {
    test('has one frame per hop, centred on the hop, and half the bins', () {
      final x = Float32List(10000);
      final s = stft.analyze(x);
      expect(s.frameCount, 10000 ~/ 256 + 1);
      expect(s.binCount, 513);
    });

    test('puts a sine in the bin of its frequency', () {
      const freq = 1500.0;
      final x = Float32List.fromList([
        for (var i = 0; i < sr ~/ 4; i++) math.sin(2 * math.pi * freq * i / sr),
      ]);
      final s = stft.analyze(x);
      final frame = s.frameCount ~/ 2;
      var best = 0;
      for (var b = 1; b < s.binCount; b++) {
        if (s.magnitude(frame, b) > s.magnitude(frame, best)) best = b;
      }
      expect(best, (freq * 1024 / sr).round());
    });

    test('gives back the signal when nothing is changed', () {
      final x = mix(
        speechTone(seconds: 0.5, sampleRate: sr, rmsDb: -20),
        whiteNoise(seconds: 0.5, sampleRate: sr, rmsDb: -40),
      );
      final y = stft.synthesize(stft.analyze(x), x.length);
      expect(y.length, x.length);
      var worst = 0.0;
      for (var i = 0; i < x.length; i++) {
        worst = math.max(worst, (x[i] - y[i]).abs());
      }
      expect(worst, lessThan(1e-4));
    });

    test('a gain of zero on every bin gives silence', () {
      final x = whiteNoise(seconds: 0.2, sampleRate: sr, rmsDb: -20);
      final s = stft.analyze(x);
      for (var f = 0; f < s.frameCount; f++) {
        for (var b = 0; b < s.binCount; b++) {
          s.scale(f, b, 0);
        }
      }
      final y = stft.synthesize(s, x.length);
      expect(peakOf(y), lessThan(1e-9));
    });
  });
}
