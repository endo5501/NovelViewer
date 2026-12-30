import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';

/// The caption gate.
///
/// It keeps the decision in one place below the UI: synthesis is reached from
/// three separate call sites (streaming generation, the edit dialog's
/// regenerate, and re-synthesis of a stored segment), and a UI-only gate would
/// leak through the paths that never touch the UI.
void main() {
  group('captionFromMemo', () {
    const irodori = IrodoriEngineConfig(
      modelDir: '/models/irodori',
      sampleRate: 48000,
      refWavPath: '/voice/narrator.wav',
    );

    test('Irodori-TTS takes the memo as the caption, whatever it says', () {
      for (final memo in <String>[' ', 'a', '怒って叫んでいる', 'x' * 1000]) {
        expect(TtsEngineConfig.captionFromMemo(irodori, memo), memo);
      }
    });

    test('a null or empty memo is no caption', () {
      expect(TtsEngineConfig.captionFromMemo(irodori, null), isNull);
      expect(TtsEngineConfig.captionFromMemo(irodori, ''), isNull);
    });

    test('the caption passes without a reference voice', () {
      const config = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
      );
      expect(TtsEngineConfig.captionFromMemo(config, '悲しげに'), '悲しげに');
    });

    test('Piper never uses the memo as a caption', () {
      const config = PiperEngineConfig(
        modelDir: '/models/piper/model.onnx',
        sampleRate: 22050,
        dicDir: '/dic',
        lengthScale: 1.0,
        noiseScale: 0.667,
        noiseW: 0.8,
      );
      expect(TtsEngineConfig.captionFromMemo(config, '怒って叫んでいる'), isNull);
    });
  });
}
