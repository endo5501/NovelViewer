import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/speech_cpp_native_bindings.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';

/// v5 Small PDD 4step takes what the app sends it, on the real library: the
/// variant's codec decoder, a reference voice and a caption, and no steps or
/// guidance (irodori-v5-pdd4 design D2, D4).
///
/// Needs the macOS build of speech.cpp and the PDD 4step Q8_0 GGUF, named by
/// the IRODORI_V5_PDD4_GGUF environment variable; skipped without them.
void main() {
  final dylib = File(p.join('macos', 'Frameworks', 'libspeech_cpp.dylib'));
  final modelPath = Platform.environment['IRODORI_V5_PDD4_GGUF'];
  final skip = !Platform.isMacOS || !dylib.existsSync()
      ? 'needs macos/Frameworks/libspeech_cpp.dylib'
      : modelPath == null || !File(modelPath).existsSync()
      ? 'needs IRODORI_V5_PDD4_GGUF naming the PDD 4step Q8_0 GGUF'
      : null;
  final decoder = IrodoriModelVariant.v5Pdd4.codecDecoder!;

  group('speech.cpp v5 PDD 4step takes what the app sends', () {
    late SpeechCppModel model;
    late Directory tempDir;

    Float32List speak(
      String text, {
      required Map<String, String> strings,
      Map<String, int> ints = const {'seed': 1},
      Map<String, double> floats = const {},
    }) {
      final request = model.newRequest(
        text,
        strings: strings,
        ints: ints,
        floats: floats,
      );
      try {
        final outcome = request.synthesize();
        return (outcome as SpeechCppAudio).samples;
      } finally {
        request.dispose();
      }
    }

    setUpAll(() {
      if (skip != null) return;
      final bindings = SpeechCppNativeBindings(
        DynamicLibrary.open(dylib.absolute.path),
      );
      model = SpeechCppModel.load(bindings, modelPath!);
      tempDir = Directory.systemTemp.createTempSync('speech_cpp_v5_pdd4_');

      final audio = speak(
        '今日は良い天気ですね。',
        strings: {'voice': 'none', 'codec_decoder': decoder},
      );
      final wav = File(p.join(tempDir.path, 'ref.wav'))
        ..writeAsBytesSync(
          WavWriter.toBytes(audio: audio, sampleRate: model.sampleRate),
        );
      model.addVoice('ref', wav.path);
    });

    tearDownAll(() {
      if (skip != null) return;
      model.dispose();
      tempDir.deleteSync(recursive: true);
    });

    test('a reference, a caption and the decoder are spoken', () {
      final audio = speak(
        'はい、そうです。',
        strings: {
          'voice': 'ref',
          'instructions': '落ち着いた声で',
          'codec_decoder': decoder,
        },
      );
      expect(audio, isNotEmpty);
      expect(audio.any((s) => s.abs() > 0.01), isTrue);
    }, skip: skip);

    test('the decoder changes the audio', () {
      // The same seed decoded by the codec's own decoder and by the
      // distilled one: the option reaches the model rather than being
      // ignored.
      final own = speak('はい。', strings: {'voice': 'ref'});
      final distilled = speak(
        'はい。',
        strings: {'voice': 'ref', 'codec_decoder': decoder},
      );
      expect(own, isNotEmpty);
      expect(distilled, isNotEmpty);
      expect(own.length == distilled.length && _same(own, distilled), isFalse);
    }, skip: skip);

    test('text with tags in it is spoken', () {
      final audio = speak(
        '[pause]この話は<whisper>実話</whisper>です。',
        strings: {'voice': 'none', 'codec_decoder': decoder},
      );
      expect(audio, isNotEmpty);
    }, skip: skip);

    test('steps are refused, which is why the app sends none', () {
      expect(
        () => speak(
          'はい。',
          strings: {'voice': 'none', 'codec_decoder': decoder},
          ints: {'seed': 1, 'steps': 40},
        ),
        throwsA(isA<SpeechCppException>()),
      );
    }, skip: skip);
  });
}

bool _same(Float32List a, Float32List b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
