import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/lame_enc_bindings.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_export_service.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:path/path.dart' as p;

void main() {
  group('extractPcmFromWav', () {
    test('extracts PCM data by skipping 44-byte WAV header', () {
      // Create a WAV with known audio data
      final audio = Float32List.fromList([0.5, -0.5, 0.25, -0.25]);
      final wavBytes = WavWriter.toBytes(audio: audio, sampleRate: 24000);

      final pcm = extractPcmFromWav(wavBytes);

      // WAV is 44 bytes header + 4 samples * 2 bytes = 52 bytes total
      expect(wavBytes.length, 52);
      // PCM data should be 8 bytes (4 samples * 2 bytes/sample)
      expect(pcm.length, 8);
      // Verify PCM data matches the data portion of WAV (after header)
      expect(pcm, wavBytes.sublist(44));
    });

    test('returns empty for WAV with only header', () {
      // Create a minimal WAV with 0 samples
      final audio = Float32List(0);
      final wavBytes = WavWriter.toBytes(audio: audio, sampleRate: 24000);

      final pcm = extractPcmFromWav(wavBytes);

      expect(pcm.length, 0);
    });

    test('handles single sample correctly', () {
      final audio = Float32List.fromList([1.0]);
      final wavBytes = WavWriter.toBytes(audio: audio, sampleRate: 24000);

      final pcm = extractPcmFromWav(wavBytes);

      // 1 sample * 2 bytes = 2 bytes
      expect(pcm.length, 2);
    });
  });

  group('encodeSegmentsToMp3', () {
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
        ? 'The LAME library is not built here'
        : null;

    late Directory tempDir;
    setUp(() => tempDir = Directory.systemTemp.createTempSync('mp3_export'));
    tearDown(() => tempDir.deleteSync(recursive: true));

    /// One second of a 440 Hz tone.
    Uint8List tone(int sampleRate) => WavWriter.toBytes(
      audio: Float32List.fromList([
        for (var i = 0; i < sampleRate; i++)
          0.5 * math.sin(2 * math.pi * 440 * i / sampleRate),
      ]),
      sampleRate: sampleRate,
    );

    Future<({DecodedMp3 mp3, List<(int, int)> progress})> export(
      List<Uint8List> wavSegments,
    ) async {
      final library = DynamicLibrary.open(libraryPath!);
      final path = p.join(tempDir.path, 'out.mp3');
      final progress = <(int, int)>[];
      await encodeSegmentsToMp3(
        wavSegments: wavSegments,
        outputPath: path,
        bitrate: 128,
        bindings: LameEncBindings(library),
        onSegmentProgress: (current, total) => progress.add((current, total)),
      );
      final decoder = Mp3Decoder(
        LameDecoderBindings.bind(
          library,
          name: libraryPath,
          operatingSystem: Platform.operatingSystem,
        ),
      );
      return (mp3: decoder.decodeFile(path), progress: progress);
    }

    /// The pitch between [from] and [to] seconds, from the zero crossings.
    double pitch(DecodedMp3 mp3, double from, double to) {
      var rising = 0;
      final end = (to * mp3.sampleRate).round();
      for (var i = (from * mp3.sampleRate).round() + 1; i < end; i++) {
        if (mp3.samples[i - 1] < 0 && mp3.samples[i] >= 0) rising++;
      }
      return rising / (to - from);
    }

    for (final rate in [22050, 24000, 48000]) {
      test('keeps the rate of an episode made at $rate Hz', () async {
        final result = await export([tone(rate), tone(rate)]);

        expect(result.mp3.sampleRate, rate);
        expect(result.mp3.channels, 1);
        expect(result.mp3.frameCount / rate, closeTo(2, 0.1));
        expect(result.progress, [(1, 2), (2, 2)]);
      }, skip: skip);
    }

    // An episode begun with a retired or another engine and finished with the
    // one in use holds segments of two rates.
    for (final rates in [
      [24000, 48000],
      [48000, 24000],
      [22050, 48000],
      [24000, 22050],
    ]) {
      test('plays every segment at its own speed, rates $rates', () async {
        final mp3 = (await export([for (final r in rates) tone(r)])).mp3;

        expect(mp3.sampleRate, rates.reduce(math.max));
        expect(mp3.frameCount / mp3.sampleRate, closeTo(2, 0.1));
        expect(pitch(mp3, 0.2, 0.8), closeTo(440, 5));
        expect(pitch(mp3, 1.2, 1.8), closeTo(440, 5));
      }, skip: skip);
    }
  });
}
