import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/text_content_renderer.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tts/support/playback_harness.dart';
import '../../tts/support/scripted_tts_isolate.dart';

/// Stopping playback and starting it again with the viewer on screen.
void main() {
  late PlaybackHarness h;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // One paragraph, so sentences run across lines and pages, with ruby.
  final text = List.generate(
    80,
    (i) => '$i番目の<ruby>文章<rt>ぶんしょう</rt></ruby>はここから始まり、しばらく続いてからようやく終わる。',
  ).join();
  final sentences = const TextSegmenter().splitIntoSentences(text);

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  TextRange visible() => h.container.read(visibleTextProvider).measure()!;
  int? highlighted() => h.container.read(ttsHighlightRangeProvider)?.start;

  Future<void> play(WidgetTester tester) async {
    // The button shows only once the state of the audio has been read from the
    // database, and it is read again after a stop. A busy machine takes longer
    // over that than settling does.
    final button = find.byIcon(Icons.play_arrow);
    for (var i = 0; i < 1000 && button.evaluate().isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await tester.pump();
    }
    final before = h.players.length;
    await tester.tap(button);
    await waitUntil(() => h.players.length > before && h.player.isPlaying);
    await settle(tester);
  }

  Future<void> stop(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.stop));
    // Until it is over, the button to resume shows the same icon as the one
    // to play.
    await waitUntil(
      () =>
          h.container.read(ttsPlaybackStateProvider) ==
          TtsPlaybackState.stopped,
    );
    await settle(tester);
    expect(highlighted(), isNull);
    expect(find.byIcon(Icons.stop), findsNothing);
  }

  for (final mode in TextDisplayMode.values) {
    void testReader(
      String name,
      Future<void> Function(WidgetTester tester) body,
    ) => testWidgets('${mode.name}: $name', (tester) async {
      await tester.runAsync(() async {
        h = await PlaybackHarness.withContainer();
        try {
          await h.register();
          await h.container.read(displayModeProvider.notifier).setMode(mode);
          await h.storeText('1_a', text);
          h.open('1_a');
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: h.container,
              child: const MaterialApp(
                locale: Locale('ja'),
                localizationsDelegates: appLocalizationsDelegates,
                supportedLocales: AppLocalizations.supportedLocales,
                home: Scaffold(
                  body: SizedBox(
                    width: 300,
                    height: 400,
                    child: TextViewerPanel(),
                  ),
                ),
              ),
            ),
          );
          await settle(tester);
          expect(find.byType(TextContentRenderer), findsOneWidget);
          await body(tester);
        } finally {
          await h.container.read(ttsPlaybackSessionProvider).stop();
          await tester.pumpWidget(const SizedBox());
          await h.dispose();
        }
      });
    });

    testReader('goes on from the sentence it was stopped at', (tester) async {
      await play(tester);
      expect(highlighted(), 0);
      for (var i = 1; i <= 40; i++) {
        h.player.finish();
        await waitUntil(() => h.player.played.length == i + 1);
        await tester.pump();
      }
      await settle(tester);
      expect(highlighted(), sentences[40].offset);
      await stop(tester);
      final place = visible();
      expect(place.start, greaterThan(0));

      await play(tester);
      expect(highlighted(), sentences[40].offset);
      expect(visible(), place);
    });

    testReader('goes on from the beginning returned to while paused', (
      tester,
    ) async {
      await play(tester);
      for (var i = 1; i <= 40; i++) {
        h.player.finish();
        await waitUntil(() => h.player.played.length == i + 1);
        await tester.pump();
      }
      await settle(tester);
      final session = h.container.read(ttsPlaybackSessionProvider);
      h.stopwatch.elapsed = const Duration(minutes: 1);
      await session.pause();
      await session.previous();
      // The move is carried out after this returns.
      await waitUntil(() => highlighted() == 0);
      await settle(tester);
      expect(h.player.played, hasLength(41));
      expect(visible().start, 0);
      await stop(tester);

      await play(tester);
      expect(highlighted(), 0);
    });

    testReader('starts on screen without turning back', (tester) async {
      // To a place that begins with the rest of a sentence.
      for (var i = 0; i < 20; i++) {
        await tester.sendKeyEvent(
          mode == TextDisplayMode.vertical
              ? LogicalKeyboardKey.arrowLeft
              : LogicalKeyboardKey.arrowDown,
        );
        await settle(tester);
        final start = visible().start;
        if (i > 1 && sentences.every((s) => s.offset != start)) break;
      }
      final place = visible();
      final first = sentences.firstWhere((s) => s.offset >= place.start);
      expect(first.offset, inExclusiveRange(place.start, place.end));

      await play(tester);
      expect(highlighted(), first.offset);
      expect(visible().start, greaterThanOrEqualTo(place.start));
      if (mode == TextDisplayMode.vertical) expect(visible(), place);
    });
  }
}
