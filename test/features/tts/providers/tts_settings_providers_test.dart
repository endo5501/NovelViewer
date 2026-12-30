import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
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
    ProviderContainer containerWith(PlatformCapabilities capabilities) {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          platformCapabilitiesProvider.overrideWithValue(capabilities),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    ProviderContainer containerOn({required bool isIOS}) => containerWith(
      PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: false),
    );

    test('the default engine is Irodori-TTS on the desktop', () {
      final container = containerOn(isIOS: false);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
      expect(prefs.getString('tts_engine_type'), isNull);
    });

    test('the default engine is Piper on iOS', () {
      final container = containerOn(isIOS: true);

      expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
      expect(prefs.getString('tts_engine_type'), isNull);
    });

    for (final (isIOS, expected) in [
      (false, TtsEngineType.irodori),
      (true, TtsEngineType.piper),
    ]) {
      test('a stored choice of the retired engine reads as the default, and '
          'is not rewritten (isIOS: $isIOS)', () async {
        await prefs.setString('tts_engine_type', 'qwen3');
        final container = containerOn(isIOS: isIOS);

        expect(container.read(ttsEngineTypeProvider), expected);
        expect(prefs.getString('tts_engine_type'), 'qwen3');
      });
    }

    test(
      'an unsupported persisted engine resolves without being rewritten',
      () async {
        await prefs.setString('tts_engine_type', 'irodori');
        final container = containerWith(
          const PlatformCapabilities(
            piperTts: true,
            irodoriTts: false,
            ttsAudioExport: true,
            appUpdate: true,
            llmSummary: true,
            onDeviceLlm: false,
          ),
        );

        expect(container.read(ttsEngineTypeProvider), TtsEngineType.piper);
        expect(prefs.getString('tts_engine_type'), 'irodori');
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

  group('irodoriModelDirProvider', () {
    test('resolves to models/Irodori-TTS-v5-Small-PDD-4step-GGUF', () {
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/home/user/NovelViewer'),
        ],
      );
      addTearDown(container.dispose);

      expect(
        container.read(irodoriModelDirProvider),
        p.join('/home/user', 'models', 'Irodori-TTS-v5-Small-PDD-4step-GGUF'),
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
