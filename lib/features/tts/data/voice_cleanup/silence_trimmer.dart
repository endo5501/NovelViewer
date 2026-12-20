import 'dart:math' as math;
import 'dart:typed_data';

/// Frames this far below the loudest frame are silence.
const _silenceBelowSpeechDb = 40.0;

/// The silence kept before the first sound and after the last.
const _marginSeconds = 0.1;

const _frameSeconds = 0.01;
const _fadeSeconds = 0.01;

/// [x] without the silence before its first sound and after its last, but
/// for a margin of 0.1 s at each end, faded over 10 ms where it was cut
/// (design D5). Pauses inside are kept. Returns [x] itself when there is
/// nothing to cut.
Float32List trimSilence(Float32List x, {required int sampleRate}) {
  final frame = math.max(1, (_frameSeconds * sampleRate).round());
  // The last frame may be shorter, so that a sound at the very end counts.
  final count = (x.length + frame - 1) ~/ frame;
  if (count == 0) return x;
  final levels = Float64List(count);
  for (var f = 0; f < count; f++) {
    final end = math.min(x.length, (f + 1) * frame);
    var sum = 0.0;
    for (var i = f * frame; i < end; i++) {
      sum += x[i] * x[i];
    }
    levels[f] =
        10 * math.log(math.max(sum / (end - f * frame), 1e-30)) / math.ln10;
  }
  // Measured from the loudest frame, so that a reference of little speech
  // and much silence is trimmed too.
  final loudestDb = levels.reduce(math.max);
  if (loudestDb <= -200) return x;
  final threshold = loudestDb - _silenceBelowSpeechDb;

  var first = 0;
  while (first < count && levels[first] < threshold) {
    first++;
  }
  var last = count - 1;
  while (last >= 0 && levels[last] < threshold) {
    last--;
  }
  if (first > last) return x;

  final margin = (_marginSeconds * sampleRate).round();
  final start = math.max(0, first * frame - margin);
  final end = math.min(x.length, (last + 1) * frame + margin);
  final cutStart = start > 0;
  final cutEnd = end < x.length;
  if (!cutStart && !cutEnd) return x;

  final copy = x.sublist(start, end);
  final fade = math.min((_fadeSeconds * sampleRate).round(), copy.length ~/ 2);
  for (var i = 0; i < fade; i++) {
    final g = i / fade;
    if (cutStart) copy[i] *= g;
    if (cutEnd) copy[copy.length - 1 - i] *= g;
  }
  return copy;
}
