import 'dart:ffi';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:novel_viewer/features/tts/data/speech_cpp_irodori_engine.dart';
import 'package:novel_viewer/features/tts/data/speech_cpp_native_bindings.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';

/// The app's sliders hand v5 any step count from 10 to 80 and either scale
/// from 0 to 10 (`irodori_settings_section.dart`). speech.cpp checks each
/// option against its own range, so the ends of the app's ranges are spoken
/// once on the real library to show none of them is refused
/// (irodori-v5-speech-cpp design D5).
///
/// Needs the macOS build of speech.cpp and the v5 Q8_0 GGUF, named by the
/// IRODORI_V5_GGUF environment variable; skipped without them.
void main() {
  final dylib = File(p.join('macos', 'Frameworks', 'libspeech_cpp.dylib'));
  final modelPath = Platform.environment['IRODORI_V5_GGUF'];
  final skip = !Platform.isMacOS || !dylib.existsSync()
      ? 'needs macos/Frameworks/libspeech_cpp.dylib'
      : modelPath == null || !File(modelPath).existsSync()
      ? 'needs IRODORI_V5_GGUF naming the v5 Q8_0 GGUF'
      : null;

  group('speech.cpp v5 takes the ends of the app ranges', () {
    late SpeechCppModel model;
    late Directory tempDir;

    setUpAll(() {
      if (skip != null) return;
      final bindings = SpeechCppNativeBindings(
        DynamicLibrary.open(dylib.absolute.path),
      );
      model = SpeechCppModel.load(bindings, modelPath!);
      tempDir = Directory.systemTemp.createTempSync('speech_cpp_v5_range_');

      // A reference voice made by the model itself, so cfg_scale_speaker has
      // something to guide.
      final request = model.newRequest(
        '今日は良い天気ですね。',
        strings: {'voice': 'none'},
        ints: {'seed': 1, 'steps': 10},
      );
      final SpeechCppSynthesis outcome;
      try {
        outcome = request.synthesize();
      } finally {
        request.dispose();
      }
      final audio = (outcome as SpeechCppAudio).samples;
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

    void speak({
      required int steps,
      required double speakerScale,
      required double captionScale,
    }) {
      final request = model.newRequest(
        'はい。',
        strings: {'voice': 'ref', 'instructions': '落ち着いた声で'},
        ints: {'seed': 1, 'steps': steps},
        floats: {
          'cfg_scale_speaker': speakerScale,
          'cfg_scale_instructions': captionScale,
        },
      );
      try {
        final outcome = request.synthesize();
        expect(outcome, isA<SpeechCppAudio>());
        expect((outcome as SpeechCppAudio).samples, isNotEmpty);
      } finally {
        request.dispose();
      }
    }

    test('the lowest values', () {
      speak(steps: 10, speakerScale: 0.0, captionScale: 0.0);
    }, skip: skip);

    test('text with its tag brackets replaced is spoken', () {
      final request = model.newRequest(
        replaceTextTagBrackets('[注]この話は<b>実話</b>です。'),
        strings: {'voice': 'none'},
        ints: {'seed': 1, 'steps': 10},
      );
      try {
        final outcome = request.synthesize();
        expect((outcome as SpeechCppAudio).samples, isNotEmpty);
      } finally {
        request.dispose();
      }
    }, skip: skip);

    test('the highest values', () {
      speak(steps: 80, speakerScale: 10.0, captionScale: 10.0);
    }, skip: skip);
  });
}
