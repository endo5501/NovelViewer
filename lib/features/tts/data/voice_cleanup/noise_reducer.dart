import 'dart:math' as math;
import 'dart:typed_data';

import 'stft.dart';

/// How much of the noise the gate takes out (design D3).
enum NoiseReductionStrength {
  weak(0.6),
  medium(0.8),
  strong(1.0);

  const NoiseReductionStrength(this.proportion);

  /// noisereduce's `prop_decrease`: the share of a gated bin removed.
  final double proportion;
}

/// The outcome of [reduceNoise].
class NoiseReduction {
  const NoiseReduction({
    required this.audio,
    required this.estimated,
    this.pauseNoiseDbBefore,
    this.pauseNoiseDbAfter,
  });

  final Float32List audio;

  /// False when the reference had no quiet part to take the noise from; then
  /// [audio] is the input, untouched.
  final bool estimated;

  /// The level, in dBFS, of the frames the noise was taken from, before and
  /// after the gate. Null when not [estimated].
  final double? pauseNoiseDbBefore;
  final double? pauseNoiseDbAfter;
}

const _stft = Stft(size: 1024, hop: 256);

/// Frames at or below this level are digital silence, not noise.
const _digitalSilenceDb = -90.0;

/// The share of the frames, quietest first, taken as the noise.
const _profileShare = 0.10;

/// The noise must lie this far below the speech to be told apart from it.
const _minSpeechOverNoiseDb = 15.0;

const _nStdThreshold = 1.5;
const _topDb = 80.0;
const _freqSmoothHz = 500.0;
const _timeSmoothMs = 50.0;

/// Lowers the steady noise of [x] by noisereduce's stationary spectral gate,
/// with the noise taken from the quietest tenth of its frames (design D3).
NoiseReduction reduceNoise(
  Float32List x, {
  required int sampleRate,
  NoiseReductionStrength strength = NoiseReductionStrength.strong,
}) {
  final frameDb = _frameLevels(x);
  final profile = _profileFrames(frameDb);
  if (profile.isEmpty) return NoiseReduction(audio: x, estimated: false);
  final noiseDb = _powerMeanDb(frameDb, profile);
  final speechDb = _percentile(frameDb, 0.9);
  if (speechDb - noiseDb < _minSpeechOverNoiseDb) {
    return NoiseReduction(audio: x, estimated: false);
  }

  final spectrum = _stft.analyze(x);
  final frames = spectrum.frameCount;
  final bins = spectrum.binCount;

  // dB of every bin, floored per bin at 80 dB below its loudest frame.
  final db = Float64List(frames * bins);
  for (var b = 0; b < bins; b++) {
    var peak = double.negativeInfinity;
    for (var f = 0; f < frames; f++) {
      final v = _ampDb(spectrum.magnitude(f, b));
      db[f * bins + b] = v;
      if (v > peak) peak = v;
    }
    for (var f = 0; f < frames; f++) {
      db[f * bins + b] = math.max(db[f * bins + b], peak - _topDb);
    }
  }

  // Per-bin threshold from the noise frames, floored the same way among them.
  final threshold = Float64List(bins);
  for (var b = 0; b < bins; b++) {
    var peak = double.negativeInfinity;
    for (final f in profile) {
      peak = math.max(peak, _ampDb(spectrum.magnitude(f, b)));
    }
    var sum = 0.0, squares = 0.0;
    for (final f in profile) {
      final v = math.max(_ampDb(spectrum.magnitude(f, b)), peak - _topDb);
      sum += v;
      squares += v * v;
    }
    final mean = sum / profile.length;
    final variance = math.max(0.0, squares / profile.length - mean * mean);
    threshold[b] = mean + _nStdThreshold * math.sqrt(variance);
  }

  final keep = 1.0 - strength.proportion;
  final mask = Float64List(frames * bins);
  for (var f = 0; f < frames; f++) {
    for (var b = 0; b < bins; b++) {
      final i = f * bins + b;
      mask[i] = (db[i] > threshold[b] ? 1.0 : 0.0) * strength.proportion + keep;
    }
  }
  final smoothed = _smooth(mask, frames, bins, sampleRate);
  for (var f = 0; f < frames; f++) {
    for (var b = 0; b < bins; b++) {
      spectrum.scale(f, b, smoothed[f * bins + b]);
    }
  }
  final audio = _stft.synthesize(spectrum, x.length);

  return NoiseReduction(
    audio: audio,
    estimated: true,
    pauseNoiseDbBefore: noiseDb,
    pauseNoiseDbAfter: _powerMeanDb(_frameLevels(audio), profile),
  );
}

double _ampDb(double amplitude) =>
    20 * math.log(amplitude + 2.220446049250313e-16) / math.ln10;

/// The RMS level, in dBFS, of the samples under each STFT frame.
Float64List _frameLevels(Float32List x) {
  final count = x.length ~/ _stft.hop + 1;
  final half = _stft.size ~/ 2;
  final out = Float64List(count);
  for (var f = 0; f < count; f++) {
    final start = math.max(0, f * _stft.hop - half);
    final end = math.min(x.length, f * _stft.hop + half);
    var sum = 0.0;
    for (var i = start; i < end; i++) {
      sum += x[i] * x[i];
    }
    final rms = math.sqrt(sum / math.max(1, end - start));
    out[f] = 20 * math.log(math.max(rms, 1e-12)) / math.ln10;
  }
  return out;
}

/// The quietest tenth of the frames that are not digital silence.
List<int> _profileFrames(Float64List frameDb) {
  final candidates = [
    for (var f = 0; f < frameDb.length; f++)
      if (frameDb[f] > _digitalSilenceDb) f,
  ]..sort((a, b) => frameDb[a].compareTo(frameDb[b]));
  if (candidates.isEmpty) return const [];
  final count = math.max(1, (candidates.length * _profileShare).floor());
  return candidates.sublist(0, count)..sort();
}

double _powerMeanDb(Float64List frameDb, List<int> frames) {
  var power = 0.0;
  for (final f in frames) {
    power += math.pow(10, frameDb[f] / 10);
  }
  return 10 * math.log(power / frames.length) / math.ln10;
}

double _percentile(Float64List values, double q) {
  final sorted = Float64List.fromList(values)..sort();
  return sorted[((sorted.length - 1) * q).round()];
}

/// noisereduce's triangular ramp: `concat(linspace(0, 1, n + 1, endpoint:
/// false), linspace(1, 0, n + 2))` without its two end zeros.
Float64List _ramp(int n) {
  final rise = [for (var i = 0; i <= n; i++) i / (n + 1)];
  final fall = [for (var i = 0; i < n + 2; i++) 1 - i / (n + 1)];
  final all = [...rise, ...fall];
  return Float64List.fromList(all.sublist(1, all.length - 1));
}

/// The mask convolved with noisereduce's smoothing filter, `same` size with
/// zeros beyond the edges. The filter is the outer product of two ramps, so
/// it is applied along frequency, then along time.
Float64List _smooth(Float64List mask, int frames, int bins, int sampleRate) {
  final nFreq = (_freqSmoothHz / (sampleRate / (_stft.size / 2))).floor();
  final nTime = (_timeSmoothMs / (_stft.hop / sampleRate * 1000)).floor();
  if (nFreq <= 1 && nTime <= 1) return mask;
  final kFreq = _ramp(math.max(1, nFreq));
  final kTime = _ramp(math.max(1, nTime));
  final total =
      kFreq.fold<double>(0, (s, v) => s + v) *
      kTime.fold<double>(0, (s, v) => s + v);

  final cf = kFreq.length ~/ 2;
  final alongFreq = Float64List(frames * bins);
  for (var f = 0; f < frames; f++) {
    for (var b = 0; b < bins; b++) {
      var acc = 0.0;
      for (var k = 0; k < kFreq.length; k++) {
        final src = b + k - cf;
        if (src >= 0 && src < bins) acc += mask[f * bins + src] * kFreq[k];
      }
      alongFreq[f * bins + b] = acc;
    }
  }
  final ct = kTime.length ~/ 2;
  final out = Float64List(frames * bins);
  for (var f = 0; f < frames; f++) {
    for (var b = 0; b < bins; b++) {
      var acc = 0.0;
      for (var k = 0; k < kTime.length; k++) {
        final src = f + k - ct;
        if (src >= 0 && src < frames) {
          acc += alongFreq[src * bins + b] * kTime[k];
        }
      }
      out[f * bins + b] = acc / total;
    }
  }
  return out;
}
