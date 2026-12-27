import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/lame_enc_bindings.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_mp3_codec.dart';
import 'package:path/path.dart' as p;

/// Round-trips audio through the LAME library the app ships, at the sample
/// rates the engines produce (Piper 22050, the retired Qwen3-TTS 24000, Irodori 48000), to fix
/// the delay a decode drops (design D4). Runs where that library has been
/// built: `scripts/build_lame_macos.sh` on macOS,
/// `scripts/build_lame_windows.bat` on Windows.
void main() {
  final libraryPath = switch (Platform.operatingSystem) {
    'macos' => p.join('macos', 'Frameworks', 'liblame_enc_ffi.dylib'),
    'windows' => p.join(
      'build',
      'windows',
      'x64',
      'runner',
      'Release',
      'lame_enc_ffi.dll',
    ),
    _ => null,
  };
  final skip = libraryPath == null || !File(libraryPath).existsSync()
      ? 'The LAME library is not built here; run scripts/build_lame_macos.sh '
            'or scripts\\build_lame_windows.bat'
      : null;

  SegmentMp3Codec codec() {
    final library = DynamicLibrary.open(libraryPath!);
    return SegmentMp3Codec.native(
      encoder: LameEncBindings(library),
      decoder: Mp3Decoder(
        LameDecoderBindings.bind(
          library,
          name: libraryPath,
          operatingSystem: Platform.operatingSystem,
        ),
      ),
    );
  }

  Int16List pcmOf(Uint8List wav) =>
      Int16List.fromList(wav.buffer.asInt16List(wav.offsetInBytes + 44));

  /// The lag (in samples) at which [b] best matches [a], searched over
  /// ±[window]. 0 means [b] lines up with [a].
  int bestLag(Int16List a, Int16List b, {int window = 200}) {
    var best = double.negativeInfinity;
    var bestLag = 0;
    for (var lag = -window; lag <= window; lag++) {
      var sum = 0.0;
      for (var i = window; i < a.length - window; i++) {
        sum += a[i] * b[i + lag].toDouble();
      }
      if (sum > best) {
        best = sum;
        bestLag = lag;
      }
    }
    return bestLag;
  }

  for (final sampleRate in [22050, 24000, 48000]) {
    group('at $sampleRate Hz', () {
      test('an impulse comes back where it went in', () {
        final pcm = Int16List(sampleRate ~/ 2);
        final at = pcm.length ~/ 3;
        pcm[at] = 30000;
        final c = codec();

        final encoded = c.encode(
          WavWriter.pcm16ToBytes(
            samples: pcm,
            sampleRate: sampleRate,
            channels: 1,
          ),
          sampleRate: sampleRate,
        );
        final back = pcmOf(
          c.decodeToWav(
            encoded.bytes,
            sampleRate: sampleRate,
            sampleCount: encoded.sampleCount,
            encoderDelay: encoded.encoderDelay,
          ),
        );

        var peak = 0;
        for (var i = 1; i < back.length; i++) {
          if (back[i].abs() > back[peak].abs()) peak = i;
        }
        expect(peak, at);
      }, skip: skip);

      test('a chirp keeps its length and lines up with the original', () {
        final n = sampleRate; // one second
        final pcm = Int16List(n);
        for (var i = 0; i < n; i++) {
          final t = i / sampleRate;
          // 200 Hz rising to 3 kHz: speech-band content with no period that
          // could match at a wrong lag.
          final phase = 2 * math.pi * (200 * t + 1400 * t * t);
          pcm[i] = (12000 * math.sin(phase)).round();
        }
        final c = codec();

        final encoded = c.encode(
          WavWriter.pcm16ToBytes(
            samples: pcm,
            sampleRate: sampleRate,
            channels: 1,
          ),
          sampleRate: sampleRate,
        );
        final back = pcmOf(
          c.decodeToWav(
            encoded.bytes,
            sampleRate: sampleRate,
            sampleCount: encoded.sampleCount,
            encoderDelay: encoded.encoderDelay,
          ),
        );

        expect(back.length, n);
        expect(bestLag(pcm, back), 0);
      }, skip: skip);
    });
  }

  test('encoding the same WAV twice gives the same MP3', () {
    final pcm = Int16List.fromList(List.generate(4800, (i) => (i * 37) % 2000));
    final wav = WavWriter.pcm16ToBytes(
      samples: pcm,
      sampleRate: 24000,
      channels: 1,
    );
    final c = codec();

    expect(
      c.encode(wav, sampleRate: 24000).sha256,
      c.encode(wav, sampleRate: 24000).sha256,
    );
  }, skip: skip);
}
