import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/wav_reader.dart';

/// A WAVE file of [data] (already interleaved bytes) with a `fmt ` chunk of
/// [formatCode], and [extraChunks] placed between `fmt ` and `data`.
Uint8List _wav({
  required int formatCode,
  required int channels,
  required int sampleRate,
  required int bitsPerSample,
  required Uint8List data,
  int? subFormatCode,
  List<(String, Uint8List)> extraChunks = const [],
}) {
  final b = BytesBuilder();
  void str(String s) => b.add(ascii.encode(s));
  void u32(int v) =>
      b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());

  final fmt = BytesBuilder();
  final extensible = subFormatCode != null;
  {
    final f = ByteData(extensible ? 40 : 16);
    f.setUint16(0, formatCode, Endian.little);
    f.setUint16(2, channels, Endian.little);
    f.setUint32(4, sampleRate, Endian.little);
    final blockAlign = channels * bitsPerSample ~/ 8;
    f.setUint32(8, sampleRate * blockAlign, Endian.little);
    f.setUint16(12, blockAlign, Endian.little);
    f.setUint16(14, bitsPerSample, Endian.little);
    if (extensible) {
      f.setUint16(16, 22, Endian.little); // cbSize
      f.setUint16(18, bitsPerSample, Endian.little); // valid bits
      f.setUint32(20, channels == 2 ? 3 : 4, Endian.little); // channel mask
      // SubFormat GUID: code, then 00000000-0010-8000-00AA00389B71.
      f.setUint16(24, subFormatCode, Endian.little);
      const tail = [
        0x00, 0x00, 0x00, 0x00, 0x10, 0x00, 0x80, 0x00, //
        0x00, 0xAA, 0x00, 0x38, 0x9B, 0x71,
      ];
      for (var i = 0; i < tail.length; i++) {
        f.setUint8(26 + i, tail[i]);
      }
    }
    fmt.add(f.buffer.asUint8List());
  }
  final fmtBytes = fmt.toBytes();

  final body = BytesBuilder();
  void chunk(String id, Uint8List payload) {
    body.add(ascii.encode(id));
    body.add(
      (ByteData(
        4,
      )..setUint32(0, payload.length, Endian.little)).buffer.asUint8List(),
    );
    body.add(payload);
    if (payload.length.isOdd) body.addByte(0);
  }

  chunk('fmt ', fmtBytes);
  for (final (id, payload) in extraChunks) {
    chunk(id, payload);
  }
  chunk('data', data);
  final bodyBytes = body.toBytes();

  str('RIFF');
  u32(4 + bodyBytes.length);
  str('WAVE');
  b.add(bodyBytes);
  return b.toBytes();
}

Uint8List _pcm16(List<int> samples) {
  final d = ByteData(samples.length * 2);
  for (var i = 0; i < samples.length; i++) {
    d.setInt16(i * 2, samples[i], Endian.little);
  }
  return d.buffer.asUint8List();
}

Uint8List _pcm24(List<int> samples) {
  final out = Uint8List(samples.length * 3);
  for (var i = 0; i < samples.length; i++) {
    final v = samples[i] & 0xFFFFFF;
    out[i * 3] = v & 0xFF;
    out[i * 3 + 1] = (v >> 8) & 0xFF;
    out[i * 3 + 2] = (v >> 16) & 0xFF;
  }
  return out;
}

Uint8List _f32(List<double> samples) {
  final d = ByteData(samples.length * 4);
  for (var i = 0; i < samples.length; i++) {
    d.setFloat32(i * 4, samples[i], Endian.little);
  }
  return d.buffer.asUint8List();
}

void main() {
  group('readWav', () {
    test('mixes stereo 16-bit PCM to mono and keeps the sample rate', () {
      final bytes = _wav(
        formatCode: 1,
        channels: 2,
        sampleRate: 44100,
        bitsPerSample: 16,
        // Frames: (16384, 0), (-32768, -32768), (8192, 8192)
        data: _pcm16([16384, 0, -32768, -32768, 8192, 8192]),
      );
      final audio = readWav(bytes, fileName: 'a.wav');
      expect(audio.sampleRate, 44100);
      expect(audio.samples.length, 3);
      expect(audio.samples[0], closeTo(0.25, 1e-4));
      expect(audio.samples[1], closeTo(-1.0, 1e-4));
      expect(audio.samples[2], closeTo(0.25, 1e-4));
    });

    test('reads 24-bit PCM', () {
      final bytes = _wav(
        formatCode: 1,
        channels: 1,
        sampleRate: 48000,
        bitsPerSample: 24,
        data: _pcm24([4194304, -8388608, 0]),
      );
      final audio = readWav(bytes, fileName: 'b.wav');
      expect(audio.sampleRate, 48000);
      expect(audio.samples[0], closeTo(0.5, 1e-6));
      expect(audio.samples[1], closeTo(-1.0, 1e-6));
      expect(audio.samples[2], 0);
    });

    test('reads 32-bit IEEE float', () {
      final bytes = _wav(
        formatCode: 3,
        channels: 1,
        sampleRate: 24000,
        bitsPerSample: 32,
        data: _f32([0.125, -0.5]),
      );
      final audio = readWav(bytes, fileName: 'c.wav');
      expect(audio.sampleRate, 24000);
      expect(audio.samples, [0.125, -0.5]);
    });

    test('reads WAVE_FORMAT_EXTENSIBLE holding 16-bit PCM', () {
      final bytes = _wav(
        formatCode: 0xFFFE,
        subFormatCode: 1,
        channels: 2,
        sampleRate: 48000,
        bitsPerSample: 16,
        data: _pcm16([16384, 16384]),
      );
      final audio = readWav(bytes, fileName: 'd.wav');
      expect(audio.samples.single, closeTo(0.5, 1e-4));
    });

    test('reads WAVE_FORMAT_EXTENSIBLE holding float', () {
      final bytes = _wav(
        formatCode: 0xFFFE,
        subFormatCode: 3,
        channels: 1,
        sampleRate: 48000,
        bitsPerSample: 32,
        data: _f32([0.75]),
      );
      final audio = readWav(bytes, fileName: 'e.wav');
      expect(audio.samples.single, 0.75);
    });

    test('skips chunks placed before the data chunk', () {
      final bytes = _wav(
        formatCode: 1,
        channels: 1,
        sampleRate: 16000,
        bitsPerSample: 16,
        data: _pcm16([16384]),
        extraChunks: [
          ('LIST', Uint8List.fromList(ascii.encode('INFOISFT'))),
          ('odd ', Uint8List(3)),
        ],
      );
      final audio = readWav(bytes, fileName: 'f.wav');
      expect(audio.sampleRate, 16000);
      expect(audio.samples.single, closeTo(0.5, 1e-4));
    });

    test('refuses WAVE_FORMAT_EXTENSIBLE whose sub-format is not PCM', () {
      final bytes = _wav(
        formatCode: 0xFFFE,
        subFormatCode: 1,
        channels: 1,
        sampleRate: 48000,
        bitsPerSample: 16,
        data: _pcm16([16384]),
      );
      // Spoil the GUID after its first two bytes: the fmt chunk body starts
      // at 20, the GUID at 20 + 24, its fixed tail at 20 + 26.
      bytes[20 + 30] ^= 0xFF;
      expect(
        () => readWav(bytes, fileName: 'odd.wav'),
        throwsA(isA<UnsupportedReferenceAudioException>()),
      );
    });

    test('refuses WAVE_FORMAT_EXTENSIBLE with a cut-short fmt chunk', () {
      final good = _wav(
        formatCode: 0xFFFE,
        subFormatCode: 1,
        channels: 1,
        sampleRate: 48000,
        bitsPerSample: 16,
        data: _pcm16([16384]),
      );
      // Say the fmt chunk is 26 bytes, ending just after the sub-format
      // code, and drop the rest of it.
      final b = BytesBuilder()
        ..add(good.sublist(0, 16))
        ..add([26, 0, 0, 0])
        ..add(good.sublist(20, 20 + 26))
        ..add(good.sublist(20 + 40));
      final cut = b.toBytes();
      ByteData.sublistView(cut).setUint32(4, cut.length - 8, Endian.little);
      expect(
        () => readWav(cut, fileName: 'short.wav'),
        throwsA(isA<UnsupportedReferenceAudioException>()),
      );
    });

    test('refuses a WAVE file without a single frame of audio', () {
      final bytes = _wav(
        formatCode: 1,
        channels: 2,
        sampleRate: 48000,
        bitsPerSample: 16,
        data: Uint8List(2), // less than one stereo frame
      );
      expect(
        () => readWav(bytes, fileName: 'empty.wav'),
        throwsA(
          isA<UnsupportedReferenceAudioException>().having(
            (e) => e.fileName,
            'fileName',
            'empty.wav',
          ),
        ),
      );
    });

    test('refuses 8-bit PCM, naming the file and the format', () {
      final bytes = _wav(
        formatCode: 1,
        channels: 1,
        sampleRate: 8000,
        bitsPerSample: 8,
        data: Uint8List.fromList([128, 200]),
      );
      expect(
        () => readWav(bytes, fileName: 'old.wav'),
        throwsA(
          isA<UnsupportedReferenceAudioException>()
              .having((e) => e.fileName, 'fileName', 'old.wav')
              .having((e) => e.reason, 'reason', contains('8-bit')),
        ),
      );
    });

    test('refuses a compressed format, naming the format code', () {
      final bytes = _wav(
        formatCode: 2, // MS ADPCM
        channels: 1,
        sampleRate: 22050,
        bitsPerSample: 4,
        data: Uint8List(4),
      );
      expect(
        () => readWav(bytes, fileName: 'adpcm.wav'),
        throwsA(
          isA<UnsupportedReferenceAudioException>()
              .having((e) => e.fileName, 'fileName', 'adpcm.wav')
              .having((e) => e.reason, 'reason', contains('2')),
        ),
      );
    });

    test('refuses bytes that are not a WAVE file', () {
      expect(
        () => readWav(
          Uint8List.fromList(ascii.encode('ID3 not a wave file')),
          fileName: 'x.wav',
        ),
        throwsA(isA<UnsupportedReferenceAudioException>()),
      );
    });

    test('refuses a WAVE file without a data chunk', () {
      final good = _wav(
        formatCode: 1,
        channels: 1,
        sampleRate: 16000,
        bitsPerSample: 16,
        data: Uint8List(0),
      );
      // Cut the file before its data chunk header.
      final cut = Uint8List.sublistView(good, 0, good.length - 8);
      expect(
        () => readWav(cut, fileName: 'cut.wav'),
        throwsA(isA<UnsupportedReferenceAudioException>()),
      );
    });
  });
}
