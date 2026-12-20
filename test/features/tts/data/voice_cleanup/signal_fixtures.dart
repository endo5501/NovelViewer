import 'dart:math' as math;
import 'dart:typed_data';

/// Synthetic signals for the reference voice cleanup tests (design D8).
///
/// Real references are the user's own recordings and stay out of `test/`;
/// these stand in for their parts: voiced speech, steady noise, mouth clicks.

/// The number of samples in [seconds] at [sampleRate].
int samplesOf(double seconds, int sampleRate) => (seconds * sampleRate).round();

/// The RMS level of [x] from [start] to [end], in dBFS. Digital silence gives
/// a very low finite level rather than minus infinity.
double rmsDb(Float32List x, {int start = 0, int? end}) {
  final stop = end ?? x.length;
  var sum = 0.0;
  for (var i = start; i < stop; i++) {
    sum += x[i] * x[i];
  }
  final rms = math.sqrt(sum / math.max(1, stop - start));
  return 20 * math.log(math.max(rms, 1e-15)) / math.ln10;
}

/// The largest absolute sample of [x].
double peakOf(Float32List x) =>
    x.fold<double>(0, (m, v) => math.max(m, v.abs()));

Float32List silence({required double seconds, required int sampleRate}) =>
    Float32List(samplesOf(seconds, sampleRate));

/// Gaussian white noise at [rmsDb] dBFS, the same for the same [seed].
Float32List whiteNoise({
  required double seconds,
  required int sampleRate,
  required double rmsDb,
  int seed = 1,
}) {
  final random = math.Random(seed);
  final out = Float32List(samplesOf(seconds, sampleRate));
  for (var i = 0; i < out.length; i++) {
    final u1 = math.max(random.nextDouble(), 1e-12);
    final u2 = random.nextDouble();
    out[i] = math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2);
  }
  return _scaledTo(out, rmsDb, 0, out.length);
}

/// A voiced sound: the harmonics of [f0] up to 5 kHz, falling as 1/k, with
/// 20 ms fades at both ends. [rmsDb] is its level between the fades.
Float32List speechTone({
  required double seconds,
  required int sampleRate,
  required double rmsDb,
  double f0 = 220,
}) {
  final out = Float32List(samplesOf(seconds, sampleRate));
  final fade = samplesOf(0.02, sampleRate);
  for (var i = 0; i < out.length; i++) {
    final t = i / sampleRate;
    var v = 0.0;
    for (var k = 1; k * f0 <= 5000; k++) {
      v += math.sin(2 * math.pi * k * f0 * t + k) / k;
    }
    final edge = math.min(i, out.length - 1 - i);
    final gain = edge >= fade
        ? 1.0
        : 0.5 - 0.5 * math.cos(math.pi * edge / fade);
    out[i] = v * gain;
  }
  return _scaledTo(out, rmsDb, fade, out.length - fade);
}

/// A mouth click: a broadband burst of [ms] milliseconds that decays
/// quickly, peaking at [peak].
Float32List click({
  required int sampleRate,
  double ms = 2,
  double peak = 0.3,
  int seed = 7,
}) {
  final random = math.Random(seed);
  final out = Float32List(samplesOf(ms / 1000, sampleRate));
  for (var i = 0; i < out.length; i++) {
    out[i] = (random.nextDouble() * 2 - 1) * math.exp(-4.0 * i / out.length);
  }
  final p = peakOf(out);
  for (var i = 0; i < out.length; i++) {
    out[i] = out[i] / p * peak;
  }
  return out;
}

/// [pieces] one after another.
Float32List concat(List<Float32List> pieces) {
  final out = Float32List(pieces.fold(0, (n, p) => n + p.length));
  var at = 0;
  for (final piece in pieces) {
    out.setAll(at, piece);
    at += piece.length;
  }
  return out;
}

/// [a] and [b] added sample by sample; the result is as long as the longer.
Float32List mix(Float32List a, Float32List b) {
  final out = Float32List(math.max(a.length, b.length));
  for (var i = 0; i < out.length; i++) {
    out[i] = (i < a.length ? a[i] : 0) + (i < b.length ? b[i] : 0);
  }
  return out;
}

/// [x] with [b] added from sample [at] on.
Float32List overlay(Float32List x, Float32List b, int at) {
  final out = Float32List.fromList(x);
  for (var i = 0; i < b.length && at + i < out.length; i++) {
    out[at + i] += b[i];
  }
  return out;
}

Float32List _scaledTo(Float32List x, double db, int start, int end) {
  final current = rmsDb(x, start: start, end: end);
  final gain = math.pow(10, (db - current) / 20).toDouble();
  for (var i = 0; i < x.length; i++) {
    x[i] *= gain;
  }
  return x;
}
