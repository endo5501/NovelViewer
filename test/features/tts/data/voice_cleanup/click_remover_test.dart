import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/click_remover.dart';

import 'signal_fixtures.dart';

const sr = 48000;

int _s(double seconds) => samplesOf(seconds, sr);

/// [lead] seconds of room tone at [floorDb], then 0.8 s of speech, then
/// 0.2 s of room tone.
Float32List _reference({double lead = 0.17, double floorDb = -80}) => mix(
  concat([
    silence(seconds: lead, sampleRate: sr),
    speechTone(seconds: 0.8, sampleRate: sr, rmsDb: -20),
    silence(seconds: 0.2, sampleRate: sr),
  ]),
  whiteNoise(seconds: lead + 1.0, sampleRate: sr, rmsDb: floorDb, seed: 11),
);

/// Every sample of [b] equals [a] except within [margin] of the spans.
void _expectUnchangedOutside(
  Float32List a,
  Float32List b,
  List<(int, int)> spans, {
  int margin = 96, // 2 ms
}) {
  for (var i = 0; i < a.length; i++) {
    final near = spans.any((s) => i >= s.$1 - margin && i < s.$2 + margin);
    if (near) continue;
    if (a[i] != b[i]) fail('sample $i changed: ${a[i]} -> ${b[i]}');
  }
}

void main() {
  group('removeClicks', () {
    test('lowers two clicks in the silence before speech', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.1);
      final first = _s(0.068), second = _s(0.145);
      final input = overlay(overlay(_reference(), pulse, first), pulse, second);
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 2);
      for (final at in [first, second]) {
        expect(
          rmsDb(result.audio, start: at, end: at + pulse.length),
          lessThan(-70),
          reason: 'click at $at',
        );
      }
    });

    test('leaves every sample more than 2 ms from a click unchanged', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.3);
      final first = _s(0.068), second = _s(0.145);
      final input = overlay(overlay(_reference(), pulse, first), pulse, second);
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 2);
      _expectUnchangedOutside(input, result.audio, [
        (first, first + pulse.length),
        (second, second + pulse.length),
      ]);
    });

    test('keeps a burst followed within 10 ms by speech, as a plosive', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.1);
      // The burst ends 3 ms before the speech starts.
      final at = _s(0.17) - pulse.length - _s(0.003);
      final input = overlay(_reference(), pulse, at);
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 0);
      expect(result.audio, input);
    });

    test('keeps a burst longer than 5 ms', () {
      final burst = click(sampleRate: sr, ms: 8, peak: 0.1);
      final input = overlay(_reference(), burst, _s(0.05));
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 0);
      expect(result.audio, input);
    });

    test('keeps a click inside speech', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.3);
      final input = overlay(_reference(), pulse, _s(0.5));
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 0);
      expect(result.audio, input);
    });

    test('lowers a click in a noisy pause to the noise, not to silence', () {
      final pulse = click(sampleRate: sr, ms: 2, peak: 0.3);
      final at = _s(0.08);
      final input = overlay(_reference(floorDb: -50), pulse, at);
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 1);
      final level = rmsDb(result.audio, start: at, end: at + pulse.length);
      expect(level, greaterThan(-60));
      expect(level, lessThan(-45));
    });

    test('works at 44.1 kHz', () {
      const rate = 44100;
      final base = mix(
        concat([
          silence(seconds: 0.17, sampleRate: rate),
          speechTone(seconds: 0.8, sampleRate: rate, rmsDb: -20),
        ]),
        whiteNoise(seconds: 0.97, sampleRate: rate, rmsDb: -80, seed: 5),
      );
      final pulse = click(sampleRate: rate, ms: 2, peak: 0.1);
      final input = overlay(base, pulse, samplesOf(0.07, rate));
      expect(removeClicks(input, sampleRate: rate).removed, 1);
    });

    test('changes nothing in a reference without clicks', () {
      final input = _reference();
      final result = removeClicks(input, sampleRate: sr);
      expect(result.removed, 0);
      expect(result.audio, input);
    });
  });
}
