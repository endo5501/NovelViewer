import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// While the app is in the background the highlight moves on with no frame
/// drawn. On return the viewer has to land on the sentence being read, both
/// in horizontal and in vertical mode, as if it had followed all along.
void main() {
  late SharedPreferences prefs;

  final longText = List.generate(200, (i) => '行${i + 1}: テストテキスト内容').join('\n');
  TextRange rangeAt(int line) {
    final offset = longText.indexOf('行$line:');
    return TextRange(start: offset, end: offset + 10);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  tearDown(() {
    TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(
      AppLifecycleState.resumed,
    );
  });

  Future<ProviderContainer> pumpPanel(
    WidgetTester tester,
    TextDisplayMode mode,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          fileContentProvider.overrideWith((ref) async => longText),
          ttsModelDirProvider.overrideWithValue('/models'),
        ],
        child: const MaterialApp(
          locale: Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(width: 300, height: 400, child: TextViewerPanel()),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TextViewerPanel)),
    );
    await container.read(displayModeProvider.notifier).setMode(mode);
    await tester.pumpAndSettle();
    return container;
  }

  /// Reads where the viewer stands: the scroll offset, or the page number.
  String position(WidgetTester tester, TextDisplayMode mode) {
    if (mode == TextDisplayMode.horizontal) {
      final view = tester.widget<SingleChildScrollView>(
        find.byType(SingleChildScrollView),
      );
      return view.controller!.offset.toStringAsFixed(1);
    }
    return tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .whereType<String>()
        .firstWhere((s) => RegExp(r'^\d+ / \d+$').hasMatch(s.trim()));
  }

  for (final mode in [TextDisplayMode.horizontal, TextDisplayMode.vertical]) {
    testWidgets('${mode.name}: returning shows the sentence being read', (
      tester,
    ) async {
      // Where following the highlight to line 150 in the front leads.
      var container = await pumpPanel(tester, mode);
      container.read(ttsHighlightRangeProvider.notifier).set(rangeAt(20));
      await tester.pumpAndSettle();
      container.read(ttsHighlightRangeProvider.notifier).set(rangeAt(150));
      await tester.pumpAndSettle();
      final expected = position(tester, mode);

      await tester.pumpWidget(const SizedBox());
      container = await pumpPanel(tester, mode);
      container.read(ttsHighlightRangeProvider.notifier).set(rangeAt(20));
      await tester.pumpAndSettle();
      final start = position(tester, mode);

      final binding = TestWidgetsFlutterBinding.instance;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      // Several sentences go by with no frame drawn.
      for (final line in [60, 100, 150]) {
        container.read(ttsHighlightRangeProvider.notifier).set(rangeAt(line));
      }
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();

      expect(start, isNot(expected));
      expect(position(tester, mode), expected);
      expect(container.read(ttsHighlightRangeProvider), rangeAt(150));
    });
  }
}
