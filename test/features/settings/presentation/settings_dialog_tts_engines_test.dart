import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/app_update/providers/update_providers.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/presentation/sections/irodori_settings_section.dart';
import 'package:novel_viewer/features/settings/presentation/sections/piper_settings_section.dart';
import 'package:novel_viewer/features/settings/presentation/sections/voice_reference_section.dart';
import 'package:novel_viewer/features/settings/presentation/settings_dialog.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The engine selector offers only the engines the platform runs, and is not
/// shown at all where there is just one (spec tts-engine-selection,
/// tts-settings).
void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  Future<void> openTtsTab(
    WidgetTester tester,
    PlatformCapabilities capabilities,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/tmp/test/NovelViewer'),
          platformCapabilitiesProvider.overrideWithValue(capabilities),
          packageInfoProvider.overrideWithValue(
            PackageInfo(
              appName: 'NovelViewer',
              packageName: 'com.endo5501.novelViewer',
              version: '1.8.4',
              buildNumber: '19',
            ),
          ),
        ],
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SettingsDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('読み上げ'));
    await tester.pumpAndSettle();
  }

  List<TtsEngineType> offeredEngines(WidgetTester tester) => tester
      .widget<SegmentedButton<TtsEngineType>>(
        find.byType(SegmentedButton<TtsEngineType>),
      )
      .segments
      .map((s) => s.value)
      .toList();

  testWidgets('iOS offers both engines, opening on Piper', (tester) async {
    await openTtsTab(
      tester,
      const PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false),
    );

    expect(offeredEngines(tester), [
      TtsEngineType.irodori,
      TtsEngineType.piper,
    ]);
    expect(find.byType(PiperSettingsSection), findsOneWidget);
    expect(find.byType(VoiceReferenceSection), findsNothing);
  });

  testWidgets(
    'a desktop platform offers both engines, opening on Irodori-TTS',
    (tester) async {
      await openTtsTab(
        tester,
        const PlatformCapabilities.forPlatform(isIOS: false, isMacOS: false),
      );

      expect(offeredEngines(tester), [
        TtsEngineType.irodori,
        TtsEngineType.piper,
      ]);
      expect(find.byType(IrodoriSettingsSection), findsOneWidget);
      expect(find.byType(VoiceReferenceSection), findsOneWidget);
    },
  );

  testWidgets('no selector is shown where one engine is supported', (
    tester,
  ) async {
    await openTtsTab(
      tester,
      const PlatformCapabilities(
        piperTts: true,
        irodoriTts: false,
        ttsAudioExport: true,
        appUpdate: true,
        llmSummary: true,
        onDeviceLlm: false,
      ),
    );

    expect(find.byType(SegmentedButton<TtsEngineType>), findsNothing);
    expect(find.byType(PiperSettingsSection), findsOneWidget);
  });
}
