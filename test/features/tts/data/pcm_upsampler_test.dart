import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/pcm_upsampler.dart';

void main() {
  Int16List tone(int hz, int sampleRate, {double amplitude = 16000}) =>
      Int16List.fromList([
        for (var i = 0; i < sampleRate ~/ 2; i++)
          (amplitude * math.sin(2 * math.pi * hz * i / sampleRate)).round(),
      ]);

  test('audio already at the target rate is returned as it is', () {
    final samples = tone(440, 24000);
    expect(upsamplePcm16(samples, from: 24000, to: 24000), same(samples));
  });

  test('nothing stays nothing', () {
    expect(upsamplePcm16(Int16List(0), from: 24000, to: 48000), isEmpty);
  });

  for (final (from, to) in [(24000, 48000), (22050, 48000), (22050, 24000)]) {
    for (final hz in [440, 6000]) {
      test('a $hz Hz tone survives $from -> $to Hz', () {
        final out = upsamplePcm16(tone(hz, from), from: from, to: to);
        final ideal = tone(hz, to);

        expect(out.length, closeTo(ideal.length, 1));
        // The edges blend into the silence around the clip.
        for (var i = 200; i < ideal.length - 200; i++) {
          expect(out[i], closeTo(ideal[i], 160), reason: 'sample $i');
        }
      });
    }
  }

  test('a full-scale square wave is clipped, not wrapped', () {
    final square = Int16List.fromList([
      for (var i = 0; i < 2400; i++) (i ~/ 40).isEven ? 32767 : -32768,
    ]);
    final out = upsamplePcm16(square, from: 24000, to: 48000);
    for (var i = 200; i < out.length - 200; i++) {
      final phase = i % 80;
      if (phase < 10 || phase > 70) continue;
      expect(out[i].isNegative, !(i ~/ 80).isEven, reason: 'sample $i');
    }
  });
}
