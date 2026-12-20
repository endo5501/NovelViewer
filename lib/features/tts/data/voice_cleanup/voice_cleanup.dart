import 'dart:math' as math;
import 'dart:typed_data';

import '../wav_writer.dart';
import 'click_remover.dart';
import 'noise_reducer.dart';
import 'reference_audio.dart';
import 'silence_trimmer.dart';

/// The steps the user chose for one cleanup (spec `voice-reference-cleanup`).
class CleanupOptions {
  const CleanupOptions({
    this.reduceNoise = true,
    this.strength = NoiseReductionStrength.strong,
    this.removeClicks = true,
    this.trimSilence = false,
  });

  final bool reduceNoise;
  final NoiseReductionStrength strength;
  final bool removeClicks;
  final bool trimSilence;

  CleanupOptions copyWith({
    bool? reduceNoise,
    NoiseReductionStrength? strength,
    bool? removeClicks,
    bool? trimSilence,
  }) => CleanupOptions(
    reduceNoise: reduceNoise ?? this.reduceNoise,
    strength: strength ?? this.strength,
    removeClicks: removeClicks ?? this.removeClicks,
    trimSilence: trimSilence ?? this.trimSilence,
  );

  @override
  bool operator ==(Object other) =>
      other is CleanupOptions &&
      other.reduceNoise == reduceNoise &&
      other.strength == strength &&
      other.removeClicks == removeClicks &&
      other.trimSilence == trimSilence;

  @override
  int get hashCode =>
      Object.hash(reduceNoise, strength, removeClicks, trimSilence);
}

/// What a cleanup did, for the dialog to show.
class CleanupSummary {
  const CleanupSummary({
    required this.noiseEstimated,
    required this.pauseNoiseDbBefore,
    required this.pauseNoiseDbAfter,
    required this.clicksRemoved,
    required this.secondsBefore,
    required this.secondsAfter,
  });

  /// Null when noise reduction was not asked for; false when it was but the
  /// reference had no quiet part to take the noise from.
  final bool? noiseEstimated;
  final double? pauseNoiseDbBefore;
  final double? pauseNoiseDbAfter;
  final int clicksRemoved;
  final double secondsBefore;
  final double secondsAfter;
}

class CleanupResult {
  const CleanupResult({required this.wavBytes, required this.summary});

  /// The processed reference: a 16-bit PCM mono WAVE at its sample rate.
  final Uint8List wavBytes;
  final CleanupSummary summary;
}

/// Cleans [audio] with the steps [options] selects, in the order clicks,
/// noise, silence (design D1), and writes the result as a WAVE (design D7).
CleanupResult cleanReference(MonoAudio audio, CleanupOptions options) {
  final rate = audio.sampleRate;
  var x = audio.samples;

  var clicks = 0;
  if (options.removeClicks) {
    final r = removeClicks(x, sampleRate: rate);
    x = r.audio;
    clicks = r.removed;
  }

  NoiseReduction? noise;
  if (options.reduceNoise) {
    noise = reduceNoise(x, sampleRate: rate, strength: options.strength);
    x = noise.audio;
  }

  if (options.trimSilence) x = trimSilence(x, sampleRate: rate);

  return CleanupResult(
    wavBytes: WavWriter.toBytes(audio: _boundPeak(x), sampleRate: rate),
    summary: CleanupSummary(
      noiseEstimated: noise?.estimated,
      pauseNoiseDbBefore: noise?.pauseNoiseDbBefore,
      pauseNoiseDbAfter: noise?.pauseNoiseDbAfter,
      clicksRemoved: clicks,
      secondsBefore: audio.seconds,
      secondsAfter: x.length / rate,
    ),
  );
}

/// [x] scaled down so that its peak is at most full scale, as speech.cpp
/// bounds a reference's peak; left as it is otherwise.
Float32List _boundPeak(Float32List x) {
  final peak = x.fold<double>(0, (m, v) => math.max(m, v.abs()));
  if (peak <= 1.0) return x;
  return Float32List.fromList([for (final v in x) v / peak]);
}
