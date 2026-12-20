import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/noise_reducer.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/voice_cleanup.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/wav_reader.dart';

import 'signal_fixtures.dart';

const sr = 48000;

int _s(double seconds) => samplesOf(seconds, sr);

/// 1.0 s pause, 1.0 s speech, 0.5 s pause, 1.0 s speech, 1.0 s pause, with
/// [noiseDb] noise throughout and two clicks in the first pause.
MonoAudio _reference({double noiseDb = -45, bool clicks = true}) {
  var x = mix(
    concat([
      silence(seconds: 1.0, sampleRate: sr),
      speechTone(seconds: 1.0, sampleRate: sr, rmsDb: -20),
      silence(seconds: 0.5, sampleRate: sr),
      speechTone(seconds: 1.0, sampleRate: sr, rmsDb: -20, f0: 180),
      silence(seconds: 1.0, sampleRate: sr),
    ]),
    whiteNoise(seconds: 4.5, sampleRate: sr, rmsDb: noiseDb),
  );
  if (clicks) {
    final pulse = click(sampleRate: sr, ms: 2, peak: 0.3);
    x = overlay(overlay(x, pulse, _s(0.4)), pulse, _s(0.7));
  }
  return MonoAudio(samples: x, sampleRate: sr);
}

MonoAudio _read(CleanupResult r) => readWav(r.wavBytes, fileName: 'out.wav');

void main() {
  group('CleanupOptions', () {
    test('defaults to strong noise reduction and click removal, no trim', () {
      const o = CleanupOptions();
      expect(o.reduceNoise, isTrue);
      expect(o.strength, NoiseReductionStrength.strong);
      expect(o.removeClicks, isTrue);
      expect(o.trimSilence, isFalse);
    });

    test('compares by value', () {
      expect(const CleanupOptions(), const CleanupOptions());
      expect(
        const CleanupOptions(),
        isNot(const CleanupOptions(strength: NoiseReductionStrength.weak)),
      );
    });
  });

  group('cleanReference', () {
    test('writes a 16-bit mono WAV at the reference sample rate', () {
      final input = _reference();
      final result = cleanReference(input, const CleanupOptions());
      expect(result.wavBytes.sublist(0, 4), 'RIFF'.codeUnits);
      final out = _read(result);
      expect(out.sampleRate, sr);
      expect(out.samples.length, input.samples.length);
      final data = ByteData.sublistView(result.wavBytes);
      expect(data.getUint16(22, Endian.little), 1); // channels
      expect(data.getUint16(34, Endian.little), 16); // bits
    });

    test('does nothing that is not selected', () {
      final input = _reference();
      final result = cleanReference(
        input,
        const CleanupOptions(reduceNoise: false, removeClicks: false),
      );
      final out = _read(result);
      for (var i = 0; i < out.samples.length; i++) {
        expect(out.samples[i], closeTo(input.samples[i], 1 / 16384));
      }
      expect(result.summary.clicksRemoved, 0);
      expect(result.summary.noiseEstimated, isNull);
      expect(result.summary.pauseNoiseDbBefore, isNull);
    });

    test('summarises the noise, the clicks and the lengths', () {
      // Clicks are taken only from pauses 30 dB under the speech (design
      // D4), so the noise here lies 35 dB under it.
      final result = cleanReference(
        _reference(noiseDb: -55),
        const CleanupOptions(),
      );
      final s = result.summary;
      expect(s.noiseEstimated, isTrue);
      expect(s.pauseNoiseDbBefore, closeTo(-55, 2));
      expect(s.pauseNoiseDbAfter, lessThan(s.pauseNoiseDbBefore! - 20));
      expect(s.clicksRemoved, 2);
      expect(s.secondsBefore, closeTo(4.5, 1e-3));
      expect(s.secondsAfter, closeTo(4.5, 1e-3));
    });

    test('trims after the noise is reduced, so noisy silence is cut', () {
      final input = _reference(clicks: false);
      final trimOnly = cleanReference(
        input,
        const CleanupOptions(
          reduceNoise: false,
          removeClicks: false,
          trimSilence: true,
        ),
      );
      // The noise lies 25 dB under the speech: not silence by itself.
      expect(trimOnly.summary.secondsAfter, closeTo(4.5, 1e-3));

      final both = cleanReference(
        input,
        const CleanupOptions(removeClicks: false, trimSilence: true),
      );
      expect(both.summary.secondsAfter, closeTo(0.1 + 2.5 + 0.1, 0.05));
    });

    test('applies the other steps when the noise cannot be estimated', () {
      // Digital silence, which is never taken as noise, then speech with
      // noise only 10 dB under it: no part to take the noise from. A click
      // sits in the digital silence.
      final x = overlay(
        concat([
          silence(seconds: 0.5, sampleRate: sr),
          mix(
            speechTone(seconds: 2, sampleRate: sr, rmsDb: -20),
            whiteNoise(seconds: 2, sampleRate: sr, rmsDb: -30),
          ),
        ]),
        click(sampleRate: sr, ms: 2, peak: 0.3),
        _s(0.2),
      );
      final result = cleanReference(
        MonoAudio(samples: x, sampleRate: sr),
        const CleanupOptions(trimSilence: true),
      );
      expect(result.summary.noiseEstimated, isFalse);
      expect(result.summary.pauseNoiseDbBefore, isNull);
      expect(result.summary.clicksRemoved, 1);
      expect(result.summary.secondsAfter, closeTo(0.1 + 2.0, 0.05));
    });

    test('scales the result down when it peaks above full scale', () {
      final loud = Float32List.fromList([0, 0.75, 1.5, -0.75, 0]);
      final result = cleanReference(
        MonoAudio(samples: loud, sampleRate: sr),
        const CleanupOptions(reduceNoise: false, removeClicks: false),
      );
      final out = _read(result).samples;
      expect(out[2], closeTo(1.0, 1e-3));
      expect(out[1], closeTo(0.5, 1e-3));
      expect(out[3], closeTo(-0.5, 1e-3));
    });
  });
}
