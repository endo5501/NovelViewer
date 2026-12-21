import 'dart:math' as math;
import 'dart:typed_data';

/// The outcome of [removeClicks].
class ClickRemoval {
  const ClickRemoval({required this.audio, required this.removed});

  final Float32List audio;

  /// The number of clicks lowered.
  final int removed;
}

/// The longest burst taken for a click; longer ones are sounds.
const _maxClickMs = 5.0;

/// How far above the local background a burst's high band must rise.
const _riseOverBackground = 10.0; // +20 dB

/// Below this the high band is silence, whatever the background.
const _absoluteFloor = 1e-5; // -100 dBFS

/// A click stands in a pause: this far below the speech on both sides.
const _pauseBelowSpeechDb = 30.0;

/// Lowers the mouth clicks of [x] that stand in a pause (design D4): short
/// high-band bursts with quiet just before and just after them. Every other
/// sample is left as it is.
ClickRemoval removeClicks(Float32List x, {required int sampleRate}) {
  int ms(double v) => math.max(1, (v * sampleRate / 1000).round());

  final envelope = _movingAverage(_highBand(x, sampleRate), ms(0.5));
  final background = _localMedian(envelope, ms(1), 20);
  final runs = _mergeRuns(_hotRuns(envelope, background), ms(2));
  final speechDb = _speechLevelDb(x, ms(10));

  final out = Float32List.fromList(x);
  var removed = 0;
  for (final (start, end) in runs) {
    if (end - start > ms(_maxClickMs)) continue;
    final before = _rmsDb(x, start - ms(15), start - ms(2));
    final after = _rmsDb(x, end + ms(2), end + ms(10));
    if (before == null && after == null) continue;
    final quiet = speechDb - _pauseBelowSpeechDb;
    if ((before ?? double.negativeInfinity) >= quiet) continue;
    if ((after ?? double.negativeInfinity) >= quiet) continue;

    final from = math.max(0, start - ms(1));
    final to = math.min(x.length, end + ms(1));
    final targetDb = before ?? after!;
    final currentDb = _rmsDb(x, from, to)!;
    final gain = math.min(1.0, math.pow(10, (targetDb - currentDb) / 20));
    final ramp = math.min(ms(1), (to - from) ~/ 2);
    for (var i = from; i < to; i++) {
      final edge = math.min(i - from, to - 1 - i);
      final g = edge >= ramp ? gain : 1 + (gain - 1) * (edge / ramp);
      out[i] = (x[i] * g).toDouble();
    }
    removed++;
  }
  return ClickRemoval(audio: removed == 0 ? x : out, removed: removed);
}

/// [x] through a 4th-order Butterworth high-pass at 2 kHz, run forward and
/// backward so that it does not shift the bursts in time.
Float64List _highBand(Float32List x, int sampleRate) {
  final y = Float64List.fromList(x);
  final sections = [
    for (final q in const [0.5411961001461970, 1.3065629648763766])
      _Biquad.highPass(2000, q, sampleRate),
  ];
  for (final s in sections) {
    s.run(y);
  }
  _reverse(y);
  for (final s in sections) {
    s.run(y);
  }
  _reverse(y);
  for (var i = 0; i < y.length; i++) {
    y[i] = y[i].abs();
  }
  return y;
}

void _reverse(Float64List y) {
  for (var i = 0, j = y.length - 1; i < j; i++, j--) {
    final t = y[i];
    y[i] = y[j];
    y[j] = t;
  }
}

class _Biquad {
  _Biquad(this.b0, this.b1, this.b2, this.a1, this.a2);

  /// The RBJ cookbook high-pass, normalised by a0.
  factory _Biquad.highPass(double fc, double q, int sampleRate) {
    final w0 = 2 * math.pi * fc / sampleRate;
    final alpha = math.sin(w0) / (2 * q);
    final c = math.cos(w0);
    final a0 = 1 + alpha;
    return _Biquad(
      (1 + c) / 2 / a0,
      -(1 + c) / a0,
      (1 + c) / 2 / a0,
      -2 * c / a0,
      (1 - alpha) / a0,
    );
  }

  final double b0, b1, b2, a1, a2;

  void run(Float64List x) {
    var x1 = 0.0, x2 = 0.0, y1 = 0.0, y2 = 0.0;
    for (var i = 0; i < x.length; i++) {
      final v = x[i];
      final y = b0 * v + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2;
      x2 = x1;
      x1 = v;
      y2 = y1;
      y1 = y;
      x[i] = y;
    }
  }
}

/// The centred moving average of [x] over [width] samples.
Float64List _movingAverage(Float64List x, int width) {
  final prefix = Float64List(x.length + 1);
  for (var i = 0; i < x.length; i++) {
    prefix[i + 1] = prefix[i] + x[i];
  }
  final out = Float64List(x.length);
  final half = width ~/ 2;
  for (var i = 0; i < x.length; i++) {
    final a = math.max(0, i - half);
    final b = math.min(x.length, i - half + width);
    out[i] = (prefix[b] - prefix[a]) / (b - a);
  }
  return out;
}

/// For each sample, the median of the means of the [block]-sample blocks
/// within [reach] blocks of its own: the background a burst rises above.
Float64List _localMedian(Float64List x, int block, int reach) {
  final blocks = (x.length + block - 1) ~/ block;
  final means = Float64List(blocks);
  for (var k = 0; k < blocks; k++) {
    final a = k * block, b = math.min(x.length, a + block);
    var sum = 0.0;
    for (var i = a; i < b; i++) {
      sum += x[i];
    }
    means[k] = sum / (b - a);
  }
  final medians = Float64List(blocks);
  for (var k = 0; k < blocks; k++) {
    final window = Float64List.fromList(
      means.sublist(math.max(0, k - reach), math.min(blocks, k + reach + 1)),
    )..sort();
    medians[k] = window[window.length ~/ 2];
  }
  return Float64List.fromList([
    for (var i = 0; i < x.length; i++) medians[i ~/ block],
  ]);
}

/// The runs of samples where the high band rises over its background.
List<(int, int)> _hotRuns(Float64List envelope, Float64List background) {
  final runs = <(int, int)>[];
  int? start;
  for (var i = 0; i < envelope.length; i++) {
    final hot =
        envelope[i] >
        math.max(background[i] * _riseOverBackground, _absoluteFloor);
    if (hot && start == null) start = i;
    if (!hot && start != null) {
      runs.add((start, i));
      start = null;
    }
  }
  if (start != null) runs.add((start, envelope.length));
  return runs;
}

/// [runs] with those less than [gap] apart joined, since one click can dip
/// under the threshold for a moment.
List<(int, int)> _mergeRuns(List<(int, int)> runs, int gap) {
  final out = <(int, int)>[];
  for (final run in runs) {
    if (out.isNotEmpty && run.$1 - out.last.$2 < gap) {
      out[out.length - 1] = (out.last.$1, run.$2);
    } else {
      out.add(run);
    }
  }
  return out;
}

/// The speech level: the 90th percentile of the RMS of [block]-sample blocks.
double _speechLevelDb(Float32List x, int block) {
  final levels = <double>[
    for (var a = 0; a + block <= x.length; a += block) _rmsDb(x, a, a + block)!,
  ]..sort();
  if (levels.isEmpty) return _rmsDb(x, 0, x.length) ?? -200;
  return levels[((levels.length - 1) * 0.9).round()];
}

/// The RMS level of [x] from [start] to [end] in dBFS, clipped to the
/// signal; null when nothing of the range lies inside it.
double? _rmsDb(Float32List x, int start, int end) {
  final a = math.max(0, start), b = math.min(x.length, end);
  if (b <= a) return null;
  var sum = 0.0;
  for (var i = a; i < b; i++) {
    sum += x[i] * x[i];
  }
  return 10 * math.log(math.max(sum / (b - a), 1e-30)) / math.ln10;
}
