import 'dart:math' as math;
import 'dart:typed_data';

/// Input samples each output sample is computed from, on either side.
const _halfTaps = 16;

/// Raises mono 16-bit [samples] from [from] Hz to [to] Hz.
///
/// A windowed-sinc interpolation: repeating or linearly joining samples would
/// add audible images of the voice above the old rate's range. The rates of
/// the engines reduce to small ratios (24000 to 48000 is 1:2, 22050 to 48000
/// is 147:320), so the filter is computed once for each fractional position.
Int16List upsamplePcm16(
  Int16List samples, {
  required int from,
  required int to,
}) {
  if (from == to) return samples;
  assert(from > 0 && from < to, 'only raises the rate');

  final divisor = from.gcd(to);
  final step = from ~/ divisor;
  final phases = to ~/ divisor;
  const taps = _halfTaps * 2;

  // Row `phase` weighs the inputs from `_halfTaps - 1` before the position to
  // `_halfTaps` after it.
  final filter = Float64List(phases * taps);
  for (var phase = 0; phase < phases; phase++) {
    var sum = 0.0;
    for (var tap = 0; tap < taps; tap++) {
      final x = tap - (_halfTaps - 1) - phase / phases;
      final sinc = x == 0 ? 1.0 : math.sin(math.pi * x) / (math.pi * x);
      final window = 0.5 + 0.5 * math.cos(math.pi * x / _halfTaps);
      sum += filter[phase * taps + tap] = sinc * window;
    }
    for (var tap = 0; tap < taps; tap++) {
      filter[phase * taps + tap] /= sum;
    }
  }

  final out = Int16List(samples.length * phases ~/ step);
  for (var i = 0; i < out.length; i++) {
    final position = i * step;
    final row = position % phases * taps;
    final first = position ~/ phases - (_halfTaps - 1);
    var value = 0.0;
    for (var tap = 0; tap < taps; tap++) {
      final index = first + tap;
      if (index < 0 || index >= samples.length) continue;
      value += samples[index] * filter[row + tap];
    }
    out[i] = value.round().clamp(-32768, 32767);
  }
  return out;
}
