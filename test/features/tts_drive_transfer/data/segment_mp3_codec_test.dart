import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_mp3_codec.dart';

Uint8List _wav(List<int> samples, {int sampleRate = 24000}) =>
    WavWriter.pcm16ToBytes(
      samples: Int16List.fromList(samples),
      sampleRate: sampleRate,
      channels: 1,
    );

Int16List _pcmOf(Uint8List wav) =>
    Int16List.fromList(wav.buffer.asInt16List(wav.offsetInBytes + 44));

int _sampleRateOf(Uint8List wav) =>
    ByteData.sublistView(wav).getUint32(24, Endian.little);

void main() {
  group('lameRoundTripDelay', () {
    test('is 1105 samples plus one MPEG-2 frame below 32 kHz', () {
      expect(lameRoundTripDelay(22050), 1105 + 576);
      expect(lameRoundTripDelay(24000), 1105 + 576);
    });

    test('is 1105 samples plus one MPEG-1 frame from 32 kHz up', () {
      expect(lameRoundTripDelay(48000), 1105 + 1152);
    });
  });

  group('SegmentMp3Codec.encode', () {
    late List<({Int16List pcm, int sampleRate, int bitrateKbps})> calls;
    late SegmentMp3Codec codec;
    final fakeMp3 = Uint8List.fromList([0xFF, 0xFB, 1, 2, 3, 4]);

    setUp(() {
      calls = [];
      codec = SegmentMp3Codec(
        encode: (pcm, {required sampleRate, required bitrateKbps}) {
          calls.add((
            pcm: pcm,
            sampleRate: sampleRate,
            bitrateKbps: bitrateKbps,
          ));
          return fakeMp3;
        },
        decode: (_) => throw UnimplementedError(),
        bitrateKbps: 64,
      );
    });

    test('hands the encoder the PCM after the WAV header', () {
      codec.encode(_wav([1, -2, 3], sampleRate: 48000), sampleRate: 48000);

      expect(calls.single.pcm, [1, -2, 3]);
      expect(calls.single.sampleRate, 48000);
      expect(calls.single.bitrateKbps, 64);
    });

    test('names the MP3 by the SHA-256 of its bytes', () {
      final encoded = codec.encode(_wav([1, 2, 3]), sampleRate: 24000);

      expect(encoded.bytes, fakeMp3);
      expect(encoded.sha256, sha256.convert(fakeMp3).toString());
    });

    test('records the sample count and the round-trip delay', () {
      final encoded = codec.encode(
        _wav(List.filled(500, 7), sampleRate: 22050),
        sampleRate: 22050,
      );

      expect(encoded.sampleCount, 500);
      expect(encoded.encoderDelay, lameRoundTripDelay(22050));
    });
  });

  group('SegmentMp3Codec.decodeToWav', () {
    SegmentMp3Codec codecDecodingTo(DecodedMp3 decoded) => SegmentMp3Codec(
      encode: (_, {required sampleRate, required bitrateKbps}) =>
          throw UnimplementedError(),
      decode: (_) => decoded,
    );

    test('drops the delay and cuts to the recorded sample count', () {
      // [delay of 3][original 4][padding 2]
      final codec = codecDecodingTo(
        DecodedMp3(
          sampleRate: 24000,
          channels: 1,
          samples: Int16List.fromList([0, 0, 0, 10, 20, 30, 40, 0, 0]),
        ),
      );

      final wav = codec.decodeToWav(
        Uint8List(1),
        sampleRate: 24000,
        sampleCount: 4,
        encoderDelay: 3,
      );

      expect(_pcmOf(wav), [10, 20, 30, 40]);
      expect(_sampleRateOf(wav), 24000);
    });

    test('fails rather than pads when the decoded audio is too short', () {
      final codec = codecDecodingTo(
        DecodedMp3(
          sampleRate: 24000,
          channels: 1,
          samples: Int16List.fromList([0, 0, 0, 10, 20]),
        ),
      );

      expect(
        () => codec.decodeToWav(
          Uint8List(1),
          sampleRate: 24000,
          sampleCount: 4,
          encoderDelay: 3,
        ),
        throwsA(isA<SegmentAudioDecodeException>()),
      );
    });

    test('fails when the MP3 is not at the episode sample rate', () {
      final codec = codecDecodingTo(
        DecodedMp3(sampleRate: 22050, channels: 1, samples: Int16List(100)),
      );

      expect(
        () => codec.decodeToWav(
          Uint8List(1),
          sampleRate: 24000,
          sampleCount: 4,
          encoderDelay: 3,
        ),
        throwsA(isA<SegmentAudioDecodeException>()),
      );
    });

    test('fails when the MP3 is not mono', () {
      final codec = codecDecodingTo(
        DecodedMp3(sampleRate: 24000, channels: 2, samples: Int16List(100)),
      );

      expect(
        () => codec.decodeToWav(
          Uint8List(1),
          sampleRate: 24000,
          sampleCount: 4,
          encoderDelay: 3,
        ),
        throwsA(isA<SegmentAudioDecodeException>()),
      );
    });
  });
}
