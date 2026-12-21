import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_language.dart';
import 'package:novel_viewer/features/tts/data/tts_model_size.dart';
import 'package:novel_viewer/features/tts/domain/tts_engine_config.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../../../test_utils/fake_file_picker_platform.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer createContainer() {
    return ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
  }

  group('ttsModelSizeProvider', () {
    test('returns small by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsModelSizeProvider), TtsModelSize.small);
    });

    test('returns persisted value', () async {
      await prefs.setString('tts_model_size', 'large');
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsModelSizeProvider), TtsModelSize.large);
    });

    test('setTtsModelSize persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(ttsModelSizeProvider.notifier)
          .setTtsModelSize(TtsModelSize.large);

      expect(container.read(ttsModelSizeProvider), TtsModelSize.large);
      expect(prefs.getString('tts_model_size'), 'large');
    });
  });

  group('ttsModelDirProvider', () {
    test('resolves to models/0.6b for small model', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(ttsModelDirProvider),
        p.join('/home/user', 'models', '0.6b'),
      );
    });

    test('resolves to models/1.7b for large model', () async {
      await prefs.setString('tts_model_size', 'large');
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(ttsModelDirProvider),
        p.join('/home/user', 'models', '1.7b'),
      );
    });

    test('returns empty string when library path is null', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(ttsModelDirProvider), '');
    });
  });

  group('ttsLanguageProvider', () {
    test('returns ja by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsLanguageProvider), TtsLanguage.ja);
    });

    test('returns persisted value', () async {
      await prefs.setString('tts_language', 'en');
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsLanguageProvider), TtsLanguage.en);
    });

    test('setLanguage persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(ttsLanguageProvider.notifier)
          .setLanguage(TtsLanguage.fr);

      expect(container.read(ttsLanguageProvider), TtsLanguage.fr);
      expect(prefs.getString('tts_language'), 'fr');
    });
  });

  group('ttsRefWavPathProvider', () {
    test('initial value is empty string', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsRefWavPathProvider), '');
    });

    test('initial value loads file name from SharedPreferences', () async {
      await prefs.setString('tts_ref_wav_path', 'narrator.mp3');
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsRefWavPathProvider), 'narrator.mp3');
    });

    test('setTtsRefWavPath stores file name and persists', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(ttsRefWavPathProvider.notifier)
          .setTtsRefWavPath('voice_sample.wav');
      expect(container.read(ttsRefWavPathProvider), 'voice_sample.wav');
      expect(prefs.getString('tts_ref_wav_path'), 'voice_sample.wav');
    });
  });

  group('ttsEngineTypeProvider resolves to an engine the platform runs', () {
    ProviderContainer containerOn({required bool isIOS}) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('the default engine resolves to Piper on iOS', () {
      final container = containerOn(isIOS: true);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
    });

    test(
      'an unsupported persisted engine resolves without being rewritten',
      () async {
        await prefs.setString('tts_engine_type', 'qwen3');
        final container = containerOn(isIOS: true);

        expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
        expect(prefs.getString('tts_engine_type'), 'qwen3');
      },
    );

    test('Irodori-TTS persisted on iOS is used as is', () async {
      await prefs.setString('tts_engine_type', 'irodori');
      final container = containerOn(isIOS: true);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
    });

    test('a supported persisted engine is used as is', () async {
      await prefs.setString('tts_engine_type', 'irodori');
      final container = containerOn(isIOS: false);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
    });

    test('selecting a supported engine still persists it', () async {
      final container = containerOn(isIOS: true);

      await container
          .read(ttsEngineTypeProvider.notifier)
          .setEngineType(TtsEngineType.piper);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
      expect(prefs.getString('tts_engine_type'), 'piper');
    });
  });

  group('ttsEngineTypeProvider', () {
    test('returns qwen3 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.qwen3);
    });

    test('returns persisted value', () async {
      await prefs.setString('tts_engine_type', 'piper');
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
    });

    test('setEngineType persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(ttsEngineTypeProvider.notifier)
          .setEngineType(TtsEngineType.piper);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
      expect(prefs.getString('tts_engine_type'), 'piper');
    });

    test('returns irodori when persisted', () async {
      await prefs.setString('tts_engine_type', 'irodori');
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
    });

    test('setEngineType(irodori) persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(ttsEngineTypeProvider.notifier)
          .setEngineType(TtsEngineType.irodori);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
      expect(prefs.getString('tts_engine_type'), 'irodori');
    });
  });

  group('piperModelNameProvider', () {
    test('returns default model name', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(
        container.read(piperModelNameProvider),
        'tsukuyomi-chan-6lang-fp16',
      );
    });

    test('setPiperModelName persists', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(piperModelNameProvider.notifier)
          .setPiperModelName('en_US-test');

      expect(container.read(piperModelNameProvider), 'en_US-test');
      expect(prefs.getString('piper_model_name'), 'en_US-test');
    });
  });

  group('piperModelDirProvider', () {
    test('resolves to models/piper', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(piperModelDirProvider),
        p.join('/home/user', 'models', 'piper'),
      );
    });

    test('returns empty string when library path is null', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(piperModelDirProvider), '');
    });
  });

  group('piperDicDirProvider', () {
    test('resolves to models/piper/open_jtalk_dic', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(piperDicDirProvider),
        p.join('/home/user', 'models', 'piper', 'open_jtalk_dic'),
      );
    });
  });

  group('piperLengthScaleProvider', () {
    test('returns 1.3 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(piperLengthScaleProvider), 1.3);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(piperLengthScaleProvider.notifier).setValue(0.8);

      expect(container.read(piperLengthScaleProvider), 0.8);
      expect(prefs.getDouble('piper_length_scale'), 0.8);
    });
  });

  group('piperNoiseScaleProvider', () {
    test('returns 0.667 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(piperNoiseScaleProvider), 0.667);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(piperNoiseScaleProvider.notifier).setValue(0.5);

      expect(container.read(piperNoiseScaleProvider), 0.5);
      expect(prefs.getDouble('piper_noise_scale'), 0.5);
    });
  });

  group('piperNoiseWProvider', () {
    test('returns 0.8 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(piperNoiseWProvider), 0.8);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container.read(piperNoiseWProvider.notifier).setValue(0.6);

      expect(container.read(piperNoiseWProvider), 0.6);
      expect(prefs.getDouble('piper_noise_w'), 0.6);
    });
  });

  group('reference voices the engine in use reads', () {
    late Directory tempDir;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('reference_voices_');
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    ProviderContainer containerOn({required bool isIOS}) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue(
            p.join(tempDir.path, 'NovelViewer'),
          ),
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('the selector and synthesis agree for every engine', () async {
      for (final isIOS in [true, false]) {
        for (final engine in TtsEngineType.values) {
          await prefs.setString('tts_engine_type', engine.name);
          final container = containerOn(isIOS: isIOS);
          final inUse = container.read(ttsEngineTypeProvider);
          final config = TtsEngineConfig.resolveFromReader(
            container.read,
            inUse,
          );

          expect(
            container.read(acceptedReferenceExtensionsProvider),
            config.acceptedReferenceExtensions,
            reason: 'isIOS=$isIOS engine=${engine.name}',
          );
        }
      }
    });

    test('the voice list holds only the files the engine reads', () async {
      final voices = Directory(p.join(tempDir.path, 'voices'))
        ..createSync(recursive: true);
      File(p.join(voices.path, 'a.wav')).writeAsStringSync('');
      File(p.join(voices.path, 'b.mp3')).writeAsStringSync('');
      await prefs.setString('tts_engine_type', 'irodori');

      final onIOS = containerOn(isIOS: true);
      final onDesktop = containerOn(isIOS: false);

      expect(await onIOS.read(voiceFilesProvider.future), ['a.wav', 'b.mp3']);
      expect(await onDesktop.read(voiceFilesProvider.future), [
        'a.wav',
        'b.mp3',
      ]);
    });
  });

  group('Irodori variants follow the platform lineup', () {
    ProviderContainer containerOn({required bool isIOS}) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('the desktop offers v3, v4, v5 and v5 PDD 4step', () {
      final container = containerOn(isIOS: false);

      expect(container.read(supportedIrodoriVariantsProvider), [
        IrodoriModelVariant.v3,
        IrodoriModelVariant.v4,
        IrodoriModelVariant.v5,
        IrodoriModelVariant.v5Pdd4,
      ]);
    });

    test('iOS offers v4.1 MF, v5 and v5 PDD 4step', () {
      final container = containerOn(isIOS: true);

      expect(container.read(supportedIrodoriVariantsProvider), [
        IrodoriModelVariant.v41Mf,
        IrodoriModelVariant.v5,
        IrodoriModelVariant.v5Pdd4,
      ]);
    });

    test('the desktop does not offer v4.1 MF, and keeps it stored', () async {
      await prefs.setString('irodori_model_variant', 'v4.1-mf');
      final container = containerOn(isIOS: false);

      expect(
        container.read(irodoriModelVariantProvider),
        IrodoriModelVariant.v3,
      );
      expect(prefs.getString('irodori_model_variant'), 'v4.1-mf');
    });

    test('a v5 choice is restored on either platform', () async {
      await prefs.setString('irodori_model_variant', 'v5');

      expect(
        containerOn(isIOS: true).read(irodoriModelVariantProvider),
        IrodoriModelVariant.v5,
      );
      expect(
        containerOn(isIOS: false).read(irodoriModelVariantProvider),
        IrodoriModelVariant.v5,
      );
    });

    test('a v5 PDD 4step choice is restored on either platform', () async {
      await prefs.setString('irodori_model_variant', 'v5-pdd4');

      expect(
        containerOn(isIOS: true).read(irodoriModelVariantProvider),
        IrodoriModelVariant.v5Pdd4,
      );
      expect(
        containerOn(isIOS: false).read(irodoriModelVariantProvider),
        IrodoriModelVariant.v5Pdd4,
      );
    });

    test('the default is v3 on the desktop', () {
      final container = containerOn(isIOS: false);

      expect(
        container.read(irodoriModelVariantProvider),
        IrodoriModelVariant.v3,
      );
    });

    test('the default is v4.1 MF on iOS', () {
      final container = containerOn(isIOS: true);

      expect(
        container.read(irodoriModelVariantProvider),
        IrodoriModelVariant.v41Mf,
      );
    });

    test('a variant iOS cannot run resolves without being rewritten', () async {
      await prefs.setString('irodori_model_variant', 'v3');
      final container = containerOn(isIOS: true);

      expect(
        container.read(irodoriModelVariantProvider),
        IrodoriModelVariant.v41Mf,
      );
      expect(prefs.getString('irodori_model_variant'), 'v3');
    });

    test('a persisted desktop choice is restored', () async {
      await prefs.setString('irodori_model_variant', 'v4');
      final container = containerOn(isIOS: false);

      expect(
        container.read(irodoriModelVariantProvider),
        IrodoriModelVariant.v4,
      );
    });

    test('the model directory follows the resolved variant on iOS', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
          platformCapabilitiesProvider.overrideWithValue(
            const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(irodoriModelDirProvider),
        p.join('/home/user', 'models', 'Irodori-TTS-v4.1-Small-MF-GGUF'),
      );
    });
  });

  group('irodoriModelDirProvider', () {
    test('resolves to models/Irodori-TTS-600M-v3-VoiceDesign-GGUF', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(irodoriModelDirProvider),
        p.join('/home/user', 'models', 'Irodori-TTS-600M-v3-VoiceDesign-GGUF'),
      );
    });

    test('returns empty string when library path is null', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue(null),
        ],
      );
      addTearDown(container.dispose);

      expect(container.read(irodoriModelDirProvider), '');
    });
  });

  group('irodoriSpeakerGuidanceScaleProvider', () {
    test('returns 5.0 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(irodoriSpeakerGuidanceScaleProvider), 5.0);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(irodoriSpeakerGuidanceScaleProvider.notifier)
          .setValue(4.2);

      expect(container.read(irodoriSpeakerGuidanceScaleProvider), 4.2);
      expect(prefs.getDouble('irodori_speaker_guidance_scale'), 4.2);
    });
  });

  group('irodoriCaptionGuidanceScaleProvider', () {
    test('returns 3.0 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(irodoriCaptionGuidanceScaleProvider), 3.0);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(irodoriCaptionGuidanceScaleProvider.notifier)
          .setValue(4.5);

      expect(container.read(irodoriCaptionGuidanceScaleProvider), 4.5);
      expect(prefs.getDouble('irodori_caption_guidance_scale'), 4.5);
    });
  });

  group('irodoriNumInferenceStepsProvider', () {
    test('returns 40 by default', () {
      final container = createContainer();
      addTearDown(container.dispose);

      expect(container.read(irodoriNumInferenceStepsProvider), 40);
    });

    test('setValue persists and updates state', () async {
      final container = createContainer();
      addTearDown(container.dispose);

      await container
          .read(irodoriNumInferenceStepsProvider.notifier)
          .setValue(20);

      expect(container.read(irodoriNumInferenceStepsProvider), 20);
      expect(prefs.getInt('irodori_num_inference_steps'), 20);
    });
  });

  group('voiceFilePickerProvider', () {
    Future<List<String>?> pick() {
      final container = createContainer();
      addTearDown(container.dispose);
      return container
          .read(voiceFilePickerProvider)
          .pick(extensions: {'.wav', '.mp3'});
    }

    test('answers every picked path and offers the extensions', () async {
      final paths = [
        p.join(Directory.systemTemp.path, '参照 音声.wav'),
        p.join(Directory.systemTemp.path, 'b.mp3'),
      ];
      final picker = FakeFilePickerPlatform(picked: paths)..install();

      expect(await pick(), paths);
      expect(picker.offeredExtensions, ['wav', 'mp3']);
    });

    test('answers null when the picker is closed without a pick', () async {
      FakeFilePickerPlatform().install();

      expect(await pick(), isNull);
    });
  });
}
