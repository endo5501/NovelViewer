import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';

void main() {
  group('PlatformCapabilities.forPlatform', () {
    test('a desktop platform supports every optional feature', () {
      const capabilities = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: false,
      );

      expect(capabilities.textToSpeech, isTrue);
      expect(capabilities.piperTts, isTrue);
      expect(capabilities.qwen3Tts, isTrue);
      expect(capabilities.irodoriTts, isTrue);
      expect(capabilities.ttsAudioExport, isTrue);
      expect(capabilities.appUpdate, isTrue);
      expect(capabilities.llmSummary, isTrue);
      expect(capabilities.voiceRecording, isTrue);
      expect(capabilities.voiceFileDragDrop, isTrue);
      expect(capabilities.voicesFolderReveal, isTrue);
      expect(capabilities.irodoriLineup, IrodoriLineup.desktop);
      expect(capabilities.backgroundSynthesis, isTrue);
      expect(capabilities.nowPlayingControls, isFalse);
    });

    test('iOS supports speech with Piper and Irodori-TTS', () {
      // Piper is built for iOS (piper-ios-build), and Irodori-TTS runs there
      // on speech.cpp (speech-cpp-ios-build). Qwen3-TTS has no iOS library,
      // and MP3 export needs a LAME build iOS does not have.
      const capabilities = PlatformCapabilities.forPlatform(
        isIOS: true,
        isMacOS: false,
      );

      expect(capabilities.textToSpeech, isTrue);
      expect(capabilities.piperTts, isTrue);
      expect(capabilities.qwen3Tts, isFalse);
      expect(capabilities.irodoriTts, isTrue);
      expect(capabilities.irodoriLineup, IrodoriLineup.ios);
      expect(capabilities.ttsAudioExport, isFalse);
      expect(capabilities.appUpdate, isFalse);
      expect(capabilities.llmSummary, isTrue);
      expect(capabilities.voiceRecording, isFalse);
      expect(capabilities.voiceFileDragDrop, isFalse);
      expect(capabilities.voicesFolderReveal, isFalse);
      // GPU work is refused in the background there (ios-background-playback).
      expect(capabilities.backgroundSynthesis, isFalse);
      expect(capabilities.nowPlayingControls, isTrue);
    });

    test('text-to-speech follows the engines', () {
      PlatformCapabilities withEngines({
        required bool piper,
        required bool qwen3,
        required bool irodori,
      }) => PlatformCapabilities(
        piperTts: piper,
        qwen3Tts: qwen3,
        irodoriTts: irodori,
        ttsAudioExport: false,
        appUpdate: false,
        llmSummary: true,
        onDeviceLlm: false,
      );

      expect(
        withEngines(piper: false, qwen3: false, irodori: false).textToSpeech,
        isFalse,
      );
      for (final (piper, qwen3, irodori) in [
        (true, false, false),
        (false, true, false),
        (false, false, true),
      ]) {
        expect(
          withEngines(
            piper: piper,
            qwen3: qwen3,
            irodori: irodori,
          ).textToSpeech,
          isTrue,
          reason: 'piper=$piper qwen3=$qwen3 irodori=$irodori',
        );
      }
    });

    test('LLM summary does not depend on the platform flag', () {
      // The work is done by a server the reader runs themselves, reached over
      // plain HTTP through a client that opens its own sockets. Nothing in
      // that path differs by platform, so the flag must not reach this
      // feature: deriving it from a shared `!isIOS` would tie it to the two
      // features that do differ.
      const asIOS = PlatformCapabilities.forPlatform(
        isIOS: true,
        isMacOS: false,
      );
      const asDesktop = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: false,
      );

      expect(asIOS.llmSummary, isTrue);
      expect(asDesktop.llmSummary, isTrue);
    });

    test('the on-device LLM is supported on Apple platforms only', () {
      const asIOS = PlatformCapabilities.forPlatform(
        isIOS: true,
        isMacOS: false,
      );
      const asMacOS = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: true,
      );

      expect(asIOS.onDeviceLlm, isTrue);
      expect(asMacOS.onDeviceLlm, isTrue);
    });

    test('the on-device LLM is unsupported off Apple platforms', () {
      const elsewhere = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: false,
      );

      expect(elsewhere.onDeviceLlm, isFalse);
    });

    test('naming the on-device LLM does not move the other features', () {
      // macOS is a desktop platform and keeps every answer it had before this
      // feature existed; only the new one distinguishes it from Windows.
      const asMacOS = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: true,
      );
      const asWindows = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: false,
      );

      expect(asMacOS.textToSpeech, asWindows.textToSpeech);
      expect(asMacOS.piperTts, asWindows.piperTts);
      expect(asMacOS.qwen3Tts, asWindows.qwen3Tts);
      expect(asMacOS.irodoriTts, asWindows.irodoriTts);
      expect(asMacOS.ttsAudioExport, asWindows.ttsAudioExport);
      expect(asMacOS.appUpdate, asWindows.appUpdate);
      expect(asMacOS.llmSummary, asWindows.llmSummary);
      expect(asMacOS.irodoriLineup, asWindows.irodoriLineup);
      expect(asMacOS.voiceRecording, asWindows.voiceRecording);
      expect(asMacOS.voiceFileDragDrop, asWindows.voiceFileDragDrop);
      expect(asMacOS.voicesFolderReveal, asWindows.voicesFolderReveal);
      expect(asMacOS.onDeviceLlm, isNot(asWindows.onDeviceLlm));
    });

    test('is evaluated from the flag alone, not from the host platform', () {
      // The test process runs on a desktop platform; passing isIOS: true still
      // yields the iOS capability set, which is what makes the model testable.
      const asIOS = PlatformCapabilities.forPlatform(
        isIOS: true,
        isMacOS: false,
      );
      const asDesktop = PlatformCapabilities.forPlatform(
        isIOS: false,
        isMacOS: false,
      );

      expect(asIOS.qwen3Tts, isNot(asDesktop.qwen3Tts));
    });
  });

  group('progress sync sign-in', () {
    test('iOS signs in through the system authentication session', () {
      const capabilities = PlatformCapabilities.forPlatform(
        isIOS: true,
        isMacOS: false,
      );

      expect(capabilities.progressSyncSignIn, ProgressSyncSignIn.ios);
    });

    test('desktop platforms sign in through the loopback flow', () {
      for (final isMacOS in [true, false]) {
        final capabilities = PlatformCapabilities.forPlatform(
          isIOS: false,
          isMacOS: isMacOS,
        );

        expect(capabilities.progressSyncSignIn, ProgressSyncSignIn.desktop);
      }
    });
  });

  test('capabilities can be constructed feature by feature', () {
    const capabilities = PlatformCapabilities(
      piperTts: true,
      qwen3Tts: false,
      irodoriTts: false,
      ttsAudioExport: false,
      appUpdate: false,
      llmSummary: true,
      onDeviceLlm: false,
    );

    expect(capabilities.textToSpeech, isTrue);
    expect(capabilities.appUpdate, isFalse);
    expect(capabilities.llmSummary, isTrue);
  });

  test('each platform inhibits sleep its own way', () {
    SleepInhibition of({
      bool isIOS = false,
      bool isMacOS = false,
      bool isWindows = false,
    }) => PlatformCapabilities.forPlatform(
      isIOS: isIOS,
      isMacOS: isMacOS,
      isWindows: isWindows,
    ).sleepInhibition;

    expect(of(isIOS: true), SleepInhibition.channel);
    expect(of(isMacOS: true), SleepInhibition.channel);
    expect(of(isWindows: true), SleepInhibition.win32);
    expect(of(), SleepInhibition.none);
  });
}
