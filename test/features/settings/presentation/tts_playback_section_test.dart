import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/presentation/settings_dialog.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  ProviderContainer build() {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue('/tmp/test/NovelViewer'),
        ttsSupportedProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  test('is off until turned on, and stays on after a restart', () async {
    final first = build();
    expect(first.read(ttsContinuousPlaybackProvider), isFalse);
    await first.read(ttsContinuousPlaybackProvider.notifier).set(true);
    expect(first.read(ttsContinuousPlaybackProvider), isTrue);

    expect(build().read(ttsContinuousPlaybackProvider), isTrue);
  });

  testWidgets('the switch is shown for every engine and keeps its value', (
    tester,
  ) async {
    final container = build();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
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

    final tile = find.widgetWithText(SwitchListTile, '次の話を続けて再生');
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(container.read(ttsContinuousPlaybackProvider), isTrue);

    for (final engine in TtsEngineType.values) {
      await container
          .read(ttsEngineTypeProvider.notifier)
          .setEngineType(engine);
      await tester.pumpAndSettle();
      expect(
        tester.widget<SwitchListTile>(tile).value,
        isTrue,
        reason: engine.name,
      );
    }
  });

  test('is worded in every supported language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      expect(l10n.settings_ttsContinuousPlayback, isNotEmpty);
      expect(l10n.settings_ttsContinuousPlaybackDescription, isNotEmpty);
      expect(l10n.tts_nextEpisodeIncomplete('第8話'), contains('第8話'));
    }
  });
}
