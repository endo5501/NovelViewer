import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

ProviderContainer _containerWith(PlatformCapabilities capabilities) {
  final container = ProviderContainer(
    overrides: [platformCapabilitiesProvider.overrideWithValue(capabilities)],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('supportedTtsEnginesProvider', () {
    test('a desktop platform offers every engine in display order', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: false, isMacOS: true),
      );

      expect(container.read(supportedTtsEnginesProvider), [
        TtsEngineType.irodori,
        TtsEngineType.piper,
      ]);
    });

    test('iOS offers both engines too', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
      );

      expect(container.read(supportedTtsEnginesProvider), [
        TtsEngineType.irodori,
        TtsEngineType.piper,
      ]);
    });

    test('lists exactly the engines the capability model supports', () {
      final container = _containerWith(
        const PlatformCapabilities(
          piperTts: false,
          irodoriTts: true,
          ttsAudioExport: true,
          appUpdate: true,
          llmSummary: true,
          onDeviceLlm: false,
        ),
      );

      expect(container.read(supportedTtsEnginesProvider), [
        TtsEngineType.irodori,
      ]);
    });
  });

  group('defaultTtsEngineProvider', () {
    test('is Irodori-TTS on the desktop and Piper on iOS', () {
      for (final (isIOS, expected) in [
        (false, TtsEngineType.irodori),
        (true, TtsEngineType.piper),
      ]) {
        final container = _containerWith(
          PlatformCapabilities.forPlatform(isIOS: isIOS, isMacOS: !isIOS),
        );

        expect(container.read(defaultTtsEngineProvider), expected);
      }
    });
  });

  group('ttsAudioExportSupportedProvider', () {
    test('is available on a desktop platform', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: false, isMacOS: false),
      );

      expect(container.read(ttsAudioExportSupportedProvider), isTrue);
    });

    test('is unavailable on iOS', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
      );

      expect(container.read(ttsAudioExportSupportedProvider), isFalse);
    });
  });

  group('irodoriLineupProvider', () {
    test('is the desktop lineup on a desktop platform', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: false, isMacOS: true),
      );

      expect(container.read(irodoriLineupProvider), IrodoriLineup.desktop);
    });

    test('is the iOS lineup on iOS', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
      );

      expect(container.read(irodoriLineupProvider), IrodoriLineup.ios);
    });
  });

  group('voice library feature providers', () {
    test('are all available on a desktop platform', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: false, isMacOS: false),
      );

      expect(container.read(voiceRecordingSupportedProvider), isTrue);
      expect(container.read(voiceFileDragDropSupportedProvider), isTrue);
      expect(container.read(voicesFolderRevealSupportedProvider), isTrue);
    });

    test('are all unavailable on iOS', () {
      final container = _containerWith(
        const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
      );

      expect(container.read(voiceRecordingSupportedProvider), isFalse);
      expect(container.read(voiceFileDragDropSupportedProvider), isFalse);
      expect(container.read(voicesFolderRevealSupportedProvider), isFalse);
    });

    test('each follows its own capability', () {
      final container = _containerWith(
        const PlatformCapabilities(
          piperTts: true,
          irodoriTts: true,
          ttsAudioExport: true,
          appUpdate: true,
          llmSummary: true,
          onDeviceLlm: false,
          voiceRecording: false,
          voiceFileDragDrop: true,
          voicesFolderReveal: false,
        ),
      );

      expect(container.read(voiceRecordingSupportedProvider), isFalse);
      expect(container.read(voiceFileDragDropSupportedProvider), isTrue);
      expect(container.read(voicesFolderRevealSupportedProvider), isFalse);
    });
  });

  test('speech stays available on iOS through Piper', () {
    final container = _containerWith(
      const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
    );

    expect(container.read(ttsSupportedProvider), isTrue);
  });
}
