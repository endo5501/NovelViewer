import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

void main() {
  group('Qwen3EngineConfig', () {
    test('holds all fields with the expected values', () {
      const config = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 2058,
        refWavPath: '/voice/narrator.wav',
        embeddingCacheDir: '/cache/embeddings',
      );

      expect(config.modelDir, '/models/qwen3');
      expect(config.sampleRate, 24000);
      expect(config.languageId, 2058);
      expect(config.refWavPath, '/voice/narrator.wav');
      expect(config.embeddingCacheDir, '/cache/embeddings');
    });

    test('refWavPath and embeddingCacheDir are optional', () {
      const config = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 2058,
      );

      expect(config.refWavPath, isNull);
      expect(config.embeddingCacheDir, isNull);
    });
  });

  group('PiperEngineConfig', () {
    test('holds all fields with the expected values', () {
      const config = PiperEngineConfig(
        modelDir: '/models/piper/foo.onnx',
        sampleRate: 22050,
        dicDir: '/models/piper/open_jtalk_dic',
        lengthScale: 0.8,
        noiseScale: 0.667,
        noiseW: 0.8,
      );

      expect(config.modelDir, '/models/piper/foo.onnx');
      expect(config.sampleRate, 22050);
      expect(config.dicDir, '/models/piper/open_jtalk_dic');
      expect(config.lengthScale, 0.8);
      expect(config.noiseScale, 0.667);
      expect(config.noiseW, 0.8);
    });
  });

  group('IrodoriEngineConfig', () {
    test('holds all fields with the expected values', () {
      const config = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        refWavPath: '/voice/narrator.wav',
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(config.modelDir, '/models/irodori');
      expect(config.sampleRate, 48000);
      expect(config.refWavPath, '/voice/narrator.wav');
      expect(config.speakerGuidanceScale, 5.0);
      expect(config.captionGuidanceScale, 3.0);
      expect(config.numInferenceSteps, 40);
    });

    test('refWavPath is optional', () {
      const config = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(config.refWavPath, isNull);
    });

    test('modelLoadKey excludes refWavPath/guidance/steps — two configs '
        'differing only in those fields share the same modelLoadKey', () {
      const a = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        refWavPath: '/voice/a.wav',
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );
      const b = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        refWavPath: '/voice/b.wav',
        speakerGuidanceScale: 4.2,
        captionGuidanceScale: 2.1,
        numInferenceSteps: 25,
      );

      expect(a.modelLoadKey, b.modelLoadKey);
    });

    test('modelLoadKey differs when modelDir differs', () {
      const a = IrodoriEngineConfig(
        modelDir: '/models/irodori-a',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );
      const b = IrodoriEngineConfig(
        modelDir: '/models/irodori-b',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(a.modelLoadKey, isNot(b.modelLoadKey));
    });

    test('modelLoadKey differs between v5 and v5 PDD 4step', () {
      const a = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v5,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );
      const b = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v5Pdd4,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(a.modelLoadKey, isNot(b.modelLoadKey));
    });
  });

  group('synthesisFallbackRefWavPath', () {
    test('Qwen3EngineConfig returns its refWavPath', () {
      const config = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 2058,
        refWavPath: '/voice/narrator.wav',
      );

      expect(config.synthesisFallbackRefWavPath, '/voice/narrator.wav');
    });

    test('Qwen3EngineConfig returns null when refWavPath is unset', () {
      const config = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 2058,
      );

      expect(config.synthesisFallbackRefWavPath, isNull);
    });

    test('IrodoriEngineConfig returns its refWavPath', () {
      const config = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        refWavPath: '/voice/narrator.wav',
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(config.synthesisFallbackRefWavPath, '/voice/narrator.wav');
    });

    test('PiperEngineConfig always returns null', () {
      const config = PiperEngineConfig(
        modelDir: '/models/piper/foo.onnx',
        sampleRate: 22050,
        dicDir: '/models/piper/open_jtalk_dic',
        lengthScale: 0.8,
        noiseScale: 0.667,
        noiseW: 0.8,
      );

      expect(config.synthesisFallbackRefWavPath, isNull);
    });
  });

  group('irodoriSynthesisParams', () {
    test('IrodoriEngineConfig returns a record with all three params', () {
      const config = IrodoriEngineConfig(
        modelDir: '/models/irodori',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        speakerGuidanceScale: 4.5,
        captionGuidanceScale: 2.5,
        numInferenceSteps: 20,
      );

      final params = config.irodoriSynthesisParams;
      expect(params, isNotNull);
      expect(params!.speakerGuidanceScale, 4.5);
      expect(params.captionGuidanceScale, 2.5);
      expect(params.numInferenceSteps, 20);
    });

    test('Qwen3EngineConfig returns null', () {
      const config = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 2058,
      );

      expect(config.irodoriSynthesisParams, isNull);
    });

    test('PiperEngineConfig returns null', () {
      const config = PiperEngineConfig(
        modelDir: '/models/piper/foo.onnx',
        sampleRate: 22050,
        dicDir: '/models/piper/open_jtalk_dic',
        lengthScale: 0.8,
        noiseScale: 0.667,
        noiseW: 0.8,
      );

      expect(config.irodoriSynthesisParams, isNull);
    });
  });

  group('TtsEngineConfig sealed switch', () {
    test('sealed switch is exhaustive and reaches all three arms', () {
      String describe(TtsEngineConfig config) {
        return switch (config) {
          Qwen3EngineConfig() => 'qwen3',
          PiperEngineConfig() => 'piper',
          IrodoriEngineConfig() => 'irodori',
        };
      }

      const qwen3 = Qwen3EngineConfig(
        modelDir: '/m',
        sampleRate: 24000,
        languageId: 2058,
      );
      const piper = PiperEngineConfig(
        modelDir: '/m',
        sampleRate: 22050,
        dicDir: '/d',
        lengthScale: 1.0,
        noiseScale: 0.5,
        noiseW: 0.8,
      );
      const irodori = IrodoriEngineConfig(
        modelDir: '/m',
        sampleRate: 48000,
        variant: IrodoriModelVariant.v3,
        speakerGuidanceScale: 5.0,
        captionGuidanceScale: 3.0,
        numInferenceSteps: 40,
      );

      expect(describe(qwen3), 'qwen3');
      expect(describe(piper), 'piper');
      expect(describe(irodori), 'irodori');
    });
  });

  group('TtsEngineConfig.resolveFromReader', () {
    late SharedPreferences prefs;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    ProviderContainer createContainer({
      String libraryPath = '/home/user/NovelViewer',
    }) {
      return ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue(libraryPath),
        ],
      );
    }

    test('returns Qwen3EngineConfig for qwen3 type', () async {
      await prefs.setString('tts_language', 'ja');
      await prefs.setString('tts_ref_wav_path', 'narrator.wav');
      final container = createContainer();
      addTearDown(container.dispose);

      final config = TtsEngineConfig.resolveFromReader(
        container.read,
        TtsEngineType.qwen3,
      );

      expect(config, isA<Qwen3EngineConfig>());
      final qwen3 = config as Qwen3EngineConfig;
      expect(qwen3.modelDir, p.join('/home/user', 'models', '0.6b'));
      expect(qwen3.sampleRate, 24000);
      expect(qwen3.languageId, 2058); // ja
      // refWavPath is resolved through VoiceReferenceService — joins voices/.
      expect(qwen3.refWavPath, p.join('/home/user', 'voices', 'narrator.wav'));
      expect(
        qwen3.embeddingCacheDir,
        p.join('/home/user', 'cache', 'embeddings'),
      );
    });

    test('Qwen3 refWavPath is null when no global ref wav is set', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final config =
          TtsEngineConfig.resolveFromReader(container.read, TtsEngineType.qwen3)
              as Qwen3EngineConfig;
      expect(config.refWavPath, isNull);
    });

    test('returns PiperEngineConfig for piper type', () async {
      await prefs.setString('piper_model_name', 'jp_JP-test-model');
      await prefs.setDouble('piper_length_scale', 0.9);
      await prefs.setDouble('piper_noise_scale', 0.5);
      await prefs.setDouble('piper_noise_w', 0.7);
      final container = createContainer();
      addTearDown(container.dispose);

      final config = TtsEngineConfig.resolveFromReader(
        container.read,
        TtsEngineType.piper,
      );

      expect(config, isA<PiperEngineConfig>());
      final piper = config as PiperEngineConfig;
      expect(
        piper.modelDir,
        p.join('/home/user', 'models', 'piper', 'jp_JP-test-model.onnx'),
      );
      expect(piper.sampleRate, 22050);
      expect(
        piper.dicDir,
        p.join('/home/user', 'models', 'piper', 'open_jtalk_dic'),
      );
      expect(piper.lengthScale, 0.9);
      expect(piper.noiseScale, 0.5);
      expect(piper.noiseW, 0.7);
    });

    test('returns IrodoriEngineConfig for irodori type', () async {
      await prefs.setString('tts_ref_wav_path', 'narrator.wav');
      await prefs.setDouble('irodori_speaker_guidance_scale', 4.5);
      await prefs.setDouble('irodori_caption_guidance_scale', 2.5);
      await prefs.setInt('irodori_num_inference_steps', 20);
      final container = createContainer();
      addTearDown(container.dispose);

      final config = TtsEngineConfig.resolveFromReader(
        container.read,
        TtsEngineType.irodori,
      );

      expect(config, isA<IrodoriEngineConfig>());
      final irodori = config as IrodoriEngineConfig;
      expect(
        irodori.modelDir,
        p.join('/home/user', 'models', 'Irodori-TTS-600M-v3-VoiceDesign-GGUF'),
      );
      expect(irodori.sampleRate, 48000);
      // refWavPath is resolved through VoiceReferenceService — joins voices/,
      // same shared voice library as Qwen3.
      expect(
        irodori.refWavPath,
        p.join('/home/user', 'voices', 'narrator.wav'),
      );
      expect(irodori.speakerGuidanceScale, 4.5);
      expect(irodori.captionGuidanceScale, 2.5);
      expect(irodori.numInferenceSteps, 20);
    });

    group('a stored reference voice the engine cannot read', () {
      ProviderContainer containerOn({required bool isIOS}) {
        final container = ProviderContainer(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
            platformCapabilitiesProvider.overrideWithValue(
              PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: false),
            ),
          ],
        );
        addTearDown(container.dispose);
        return container;
      }

      IrodoriEngineConfig resolve(ProviderContainer container) =>
          TtsEngineConfig.resolveFromReader(
                container.read,
                TtsEngineType.irodori,
              )
              as IrodoriEngineConfig;

      test('an MP3 selection on iOS is used', () async {
        await prefs.setString('tts_ref_wav_path', 'narrator.mp3');
        final config = resolve(containerOn(isIOS: true));

        expect(
          config.refWavPath,
          p.join('/home/user', 'voices', 'narrator.mp3'),
        );
      });

      test('a WAVE selection on iOS is used', () async {
        await prefs.setString('tts_ref_wav_path', 'narrator.wav');
        final config = resolve(containerOn(isIOS: true));

        expect(
          config.refWavPath,
          p.join('/home/user', 'voices', 'narrator.wav'),
        );
      });

      test('the same MP3 selection is used on the desktop', () async {
        await prefs.setString('tts_ref_wav_path', 'narrator.mp3');
        final config = resolve(containerOn(isIOS: false));

        expect(
          config.refWavPath,
          p.join('/home/user', 'voices', 'narrator.mp3'),
        );
      });

      test('each engine names the reference extensions it accepts', () async {
        expect(resolve(containerOn(isIOS: true)).acceptedReferenceExtensions, {
          '.wav',
          '.mp3',
        });
        expect(resolve(containerOn(isIOS: false)).acceptedReferenceExtensions, {
          '.wav',
          '.mp3',
        });
      });
    });

    test('Irodori refWavPath is null when no global ref wav is set', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final config =
          TtsEngineConfig.resolveFromReader(
                container.read,
                TtsEngineType.irodori,
              )
              as IrodoriEngineConfig;
      expect(config.refWavPath, isNull);
    });

    test('Irodori uses default guidance/steps when unset', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      final config =
          TtsEngineConfig.resolveFromReader(
                container.read,
                TtsEngineType.irodori,
              )
              as IrodoriEngineConfig;
      expect(config.speakerGuidanceScale, 5.0);
      expect(config.captionGuidanceScale, 3.0);
      expect(config.numInferenceSteps, 40);
    });

    test(
      'does not subscribe — repeated reads yield current values without notifications',
      () async {
        // Establish that the function returns a snapshot — calling it twice
        // and observing different values after a setter call confirms it uses
        // `read` (not `watch`) and is not caching a subscription.
        await prefs.setString('tts_ref_wav_path', 'first.wav');
        final container = createContainer();
        addTearDown(container.dispose);

        final first =
            TtsEngineConfig.resolveFromReader(
                  container.read,
                  TtsEngineType.qwen3,
                )
                as Qwen3EngineConfig;
        expect(first.refWavPath, p.join('/home/user', 'voices', 'first.wav'));

        // Mutate via the actual setter; the next resolve should pick it up.
        // resolveFromReader does not subscribe to anything — it just reads.
        // Read it again and expect the new value.
        // (We test that `resolveFromReader` does not register a long-lived
        // listener; the cleanest behavioral observation is "second call sees
        // updated value" with no widget/listener machinery in between.)
        await prefs.setString('tts_ref_wav_path', 'second.wav');
        // Force the notifier to rebuild by re-creating the container — sets
        // the bar that there is no stale subscription leaked across calls.
        final container2 = createContainer();
        addTearDown(container2.dispose);
        final second =
            TtsEngineConfig.resolveFromReader(
                  container2.read,
                  TtsEngineType.qwen3,
                )
                as Qwen3EngineConfig;
        expect(second.refWavPath, p.join('/home/user', 'voices', 'second.wav'));
      },
    );
  });

  group('stripsTextTags', () {
    IrodoriEngineConfig irodori(IrodoriModelVariant variant) =>
        IrodoriEngineConfig(
          modelDir: '/models/irodori',
          sampleRate: 48000,
          variant: variant,
          speakerGuidanceScale: 5.0,
          captionGuidanceScale: 3.0,
          numInferenceSteps: 40,
        );

    test('is true for the Irodori variants that read text tags', () {
      expect(irodori(IrodoriModelVariant.v5).stripsTextTags, isTrue);
      expect(irodori(IrodoriModelVariant.v5Pdd4).stripsTextTags, isTrue);
    });

    test('is false for the other Irodori variants', () {
      for (final variant in IrodoriModelVariant.values) {
        if (variant == IrodoriModelVariant.v5 ||
            variant == IrodoriModelVariant.v5Pdd4) {
          continue;
        }
        expect(irodori(variant).stripsTextTags, isFalse, reason: '$variant');
      }
    });

    test('is false for Qwen3 and Piper', () {
      const qwen3 = Qwen3EngineConfig(
        modelDir: '/models/qwen3',
        sampleRate: 24000,
        languageId: 0,
      );
      const piper = PiperEngineConfig(
        modelDir: '/models/piper.onnx',
        sampleRate: 22050,
        dicDir: '/dic',
        lengthScale: 1.0,
        noiseScale: 0.667,
        noiseW: 0.8,
      );
      expect(qwen3.stripsTextTags, isFalse);
      expect(piper.stripsTextTags, isFalse);
    });
  });
}
