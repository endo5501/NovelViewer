import 'dart:math' as math;
import 'dart:typed_data';

import 'package:fftea/fftea.dart';

/// The short-time spectrum of a signal: [frameCount] frames of [binCount]
/// complex bins, from 0 Hz to half the sample rate.
class Spectrogram {
  Spectrogram._(this.frameCount, this.binCount)
    : _re = Float64List(frameCount * binCount),
      _im = Float64List(frameCount * binCount);

  final int frameCount;
  final int binCount;
  final Float64List _re;
  final Float64List _im;

  double magnitude(int frame, int bin) {
    final i = frame * binCount + bin;
    return math.sqrt(_re[i] * _re[i] + _im[i] * _im[i]);
  }

  /// Multiplies one bin by [gain].
  void scale(int frame, int bin, double gain) {
    final i = frame * binCount + bin;
    _re[i] *= gain;
    _im[i] *= gain;
  }
}

/// A short-time Fourier transform with a periodic Hann window of [size]
/// samples moved [hop] samples a frame (design D3).
///
/// Frame k is centred on sample k × [hop]; the signal is padded with half a
/// window of zeros at each end, so that every sample is covered and
/// [synthesize] gives back the signal [analyze] was given.
class Stft {
  const Stft({this.size = 1024, this.hop = 256});

  final int size;
  final int hop;

  Float64List get _window => Float64List.fromList([
    for (var i = 0; i < size; i++) 0.5 - 0.5 * math.cos(2 * math.pi * i / size),
  ]);

  Spectrogram analyze(Float32List x) {
    final window = _window;
    final fft = FFT(size);
    final half = size ~/ 2;
    final out = Spectrogram._(x.length ~/ hop + 1, half + 1);
    final frame = Float64List(size);
    for (var f = 0; f < out.frameCount; f++) {
      final start = f * hop - half;
      for (var i = 0; i < size; i++) {
        final j = start + i;
        frame[i] = j >= 0 && j < x.length ? x[j] * window[i] : 0;
      }
      final spectrum = fft.realFft(frame);
      for (var b = 0; b <= half; b++) {
        out._re[f * out.binCount + b] = spectrum[b].x;
        out._im[f * out.binCount + b] = spectrum[b].y;
      }
    }
    return out;
  }

  /// The signal of [s], [length] samples long, by weighted overlap-add.
  Float32List synthesize(Spectrogram s, int length) {
    final window = _window;
    final fft = FFT(size);
    final half = size ~/ 2;
    final sum = Float64List(length);
    final weight = Float64List(length);
    final spectrum = Float64x2List(size);
    for (var f = 0; f < s.frameCount; f++) {
      for (var b = 0; b <= half; b++) {
        final i = f * s.binCount + b;
        spectrum[b] = Float64x2(s._re[i], s._im[i]);
      }
      for (var b = half + 1; b < size; b++) {
        final mirror = spectrum[size - b];
        spectrum[b] = Float64x2(mirror.x, -mirror.y);
      }
      final frame = fft.realInverseFft(spectrum);
      final start = f * hop - half;
      for (var i = 0; i < size; i++) {
        final j = start + i;
        if (j < 0 || j >= length) continue;
        sum[j] += frame[i] * window[i];
        weight[j] += window[i] * window[i];
      }
    }
    final out = Float32List(length);
    for (var j = 0; j < length; j++) {
      out[j] = weight[j] > 1e-10 ? sum[j] / weight[j] : 0;
    }
    return out;
  }
}
