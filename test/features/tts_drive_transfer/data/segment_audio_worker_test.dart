import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_audio_worker.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/segment_mp3_codec.dart';

/// Built inside the worker isolate, so it has to be a top-level function.
/// "Encodes" to the PCM's first sample repeated, and "decodes" an MP3 whose
/// first byte is 0 as too short, so a test can tell results apart and make a
/// decode fail.
SegmentMp3Codec _fakeCodec() => SegmentMp3Codec(
  encode: (pcm, {required sampleRate, required bitrateKbps}) =>
      Uint8List.fromList([pcm.first & 0xFF, sampleRate ~/ 1000]),
  decode: (mp3) => DecodedMp3(
    sampleRate: 24000,
    channels: 1,
    samples: Int16List.fromList(
      mp3.first == 0 ? [1] : List.generate(10, (i) => mp3.first + i),
    ),
  ),
);

/// Stands in for a build whose LAME library is missing (iOS keeps the
/// framework out of Git, so a build without it is a real case).
SegmentMp3Codec _missingLibrary() =>
    throw ArgumentError('Failed to load dynamic library lame_enc_ffi');

Uint8List _wav(int firstSample) => WavWriter.pcm16ToBytes(
  samples: Int16List.fromList([firstSample, 0, 0]),
  sampleRate: 24000,
  channels: 1,
);

void main() {
  late SegmentAudioWorker worker;

  setUp(() async {
    worker = await SegmentAudioWorker.spawn(createCodec: _fakeCodec);
  });

  tearDown(() => worker.dispose());

  test('encodes in the worker and returns the encoded segment', () async {
    final encoded = await worker.encode(_wav(7), sampleRate: 24000);

    expect(encoded.bytes, [7, 24]);
    expect(encoded.sampleCount, 3);
    expect(encoded.encoderDelay, lameRoundTripDelay(24000));
  });

  test('requests sent at once each get their own result', () async {
    final results = await Future.wait([
      for (var i = 1; i <= 20; i++) worker.encode(_wav(i), sampleRate: 24000),
    ]);

    expect(
      [for (final r in results) r.bytes.first],
      [for (var i = 1; i <= 20; i++) i],
    );
  });

  test('decodes in the worker and returns the trimmed WAV', () async {
    final wav = await worker.decodeToWav(
      Uint8List.fromList([100]),
      sampleRate: 24000,
      sampleCount: 3,
      encoderDelay: 2,
    );

    expect(wav.buffer.asInt16List(wav.offsetInBytes + 44), [102, 103, 104]);
  });

  test('a decode failure arrives as SegmentAudioDecodeException', () async {
    await expectLater(
      worker.decodeToWav(
        Uint8List.fromList([0]),
        sampleRate: 24000,
        sampleCount: 3,
        encoderDelay: 2,
      ),
      throwsA(isA<SegmentAudioDecodeException>()),
    );

    // The worker survives a failed request.
    expect((await worker.encode(_wav(5), sampleRate: 24000)).bytes.first, 5);
  });

  test('a request after dispose fails', () async {
    await worker.dispose();

    await expectLater(
      worker.encode(_wav(1), sampleRate: 24000),
      throwsA(isA<StateError>()),
    );
  });

  test(
    'a codec that cannot be made fails the spawn instead of hanging',
    () async {
      await expectLater(
        SegmentAudioWorker.spawn(
          createCodec: _missingLibrary,
        ).timeout(const Duration(seconds: 5)),
        throwsA(
          isA<SegmentAudioUnavailableException>().having(
            (e) => e.toString(),
            'message',
            contains('lame_enc_ffi'),
          ),
        ),
      );
    },
  );
}
