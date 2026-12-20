import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/mp3_decoder.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio_loader.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('ref_loader_test'));
  tearDown(() => dir.deleteSync(recursive: true));

  String writeWav(String name, List<double> samples, int rate) {
    final path = p.join(dir.path, name);
    File(path).writeAsBytesSync(
      WavWriter.toBytes(audio: Float32List.fromList(samples), sampleRate: rate),
    );
    return path;
  }

  DecodedMp3 neverDecode(String path) => fail('MP3 decoder used for $path');

  group('loadReferenceAudio', () {
    test('reads a WAV reference by its extension, in any case', () {
      final path = writeWav('Voice.WAV', [0.5, -0.5], 22050);
      final audio = loadReferenceAudio(path, decodeMp3: neverDecode);
      expect(audio.sampleRate, 22050);
      expect(audio.samples[0], closeTo(0.5, 1e-4));
      expect(audio.samples[1], closeTo(-0.5, 1e-4));
    });

    test('decodes an MP3 reference and mixes it to mono', () {
      final path = p.join(dir.path, 'voice.mp3');
      File(path).writeAsBytesSync([1, 2, 3]);
      String? decoded;
      final audio = loadReferenceAudio(
        path,
        decodeMp3: (path) {
          decoded = path;
          return DecodedMp3(
            sampleRate: 48000,
            channels: 2,
            samples: Int16List.fromList([16384, 0, -16384, -16384]),
          );
        },
      );
      expect(decoded, path);
      expect(audio.sampleRate, 48000);
      expect(audio.samples.length, 2);
      expect(audio.samples[0], closeTo(0.25, 1e-4));
      expect(audio.samples[1], closeTo(-0.5, 1e-4));
    });

    test('says MP3 cannot be decoded here when the decoder is missing', () {
      final path = p.join(dir.path, 'りりむ.mp3');
      File(path).writeAsBytesSync([1, 2, 3]);
      expect(
        () => loadReferenceAudio(
          path,
          decodeMp3: (_) => throw const Mp3DecoderUnavailableException(
            'liblame_enc_ffi.dylib',
            'scripts/build_lame_macos.sh',
          ),
        ),
        throwsA(
          isA<UnsupportedReferenceAudioException>()
              .having((e) => e.fileName, 'fileName', 'りりむ.mp3')
              .having(
                (e) => e.problem,
                'problem',
                ReferenceAudioProblem.mp3DecoderUnavailable,
              ),
        ),
      );
    });

    test('reports an MP3 that does not decode as an unsupported file', () {
      final path = p.join(dir.path, 'broken.mp3');
      File(path).writeAsBytesSync([1, 2, 3]);
      expect(
        () => loadReferenceAudio(
          path,
          decodeMp3: (path) => throw Mp3DecodeException(path, 'no frames'),
        ),
        throwsA(
          isA<UnsupportedReferenceAudioException>()
              .having((e) => e.fileName, 'fileName', 'broken.mp3')
              .having(
                (e) => e.problem,
                'problem',
                ReferenceAudioProblem.unsupportedFormat,
              )
              .having((e) => e.reason, 'reason', contains('no frames')),
        ),
      );
    });

    test('refuses an MP3 that decodes to no audio', () {
      final path = p.join(dir.path, 'silent.mp3');
      File(path).writeAsBytesSync([1, 2, 3]);
      expect(
        () => loadReferenceAudio(
          path,
          decodeMp3: (_) =>
              DecodedMp3(sampleRate: 48000, channels: 1, samples: Int16List(0)),
        ),
        throwsA(
          isA<UnsupportedReferenceAudioException>().having(
            (e) => e.fileName,
            'fileName',
            'silent.mp3',
          ),
        ),
      );
    });

    test('refuses an extension the cleanup does not read', () {
      final path = p.join(dir.path, 'voice.ogg');
      File(path).writeAsBytesSync([1, 2, 3]);
      expect(
        () => loadReferenceAudio(path, decodeMp3: neverDecode),
        throwsA(
          isA<UnsupportedReferenceAudioException>().having(
            (e) => e.problem,
            'problem',
            ReferenceAudioProblem.unsupportedFormat,
          ),
        ),
      );
    });

    test('reports a WAV file that cannot be read', () {
      final path = p.join(dir.path, 'gone.wav');
      expect(
        () => loadReferenceAudio(path, decodeMp3: neverDecode),
        throwsA(
          isA<UnsupportedReferenceAudioException>()
              .having((e) => e.fileName, 'fileName', 'gone.wav')
              .having(
                (e) => e.problem,
                'problem',
                ReferenceAudioProblem.unreadable,
              ),
        ),
      );
    });
  });
}
