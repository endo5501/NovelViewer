import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/episode_navigation/providers/pending_file_entry_intent_provider.dart';
import 'package:novel_viewer/features/reading_progress/domain/body_position.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_progress_providers.dart';
import 'package:novel_viewer/features/settings/data/text_display_mode.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/data/ruby_text_parser.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/text_content_renderer.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../tts/support/playback_harness.dart';
import '../../tts/support/scripted_tts_isolate.dart';

/// What the viewer shows as playback goes on into the next episode.
void main() {
  late PlaybackHarness h;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  String lines(String name) =>
      List.generate(150, (i) => '$name行${i + 1}のテスト内容。').join('\n');

  /// The start of the 1-based [line] of an episode made by [lines].
  int lineStart(String name, int line) => lines(name).indexOf('$name行$lineの');

  Future<void> pumpPanel(WidgetTester tester) => tester.pumpWidget(
    UncontrolledProviderScope(
      container: h.container,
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

  String? shownContent(WidgetTester tester) => tester
      .widgetList<TextContentRenderer>(find.byType(TextContentRenderer))
      .map((w) => w.content)
      .firstOrNull;

  /// Reads where the viewer stands: the scroll offset, or the page number.
  String position(WidgetTester tester, TextDisplayMode mode) {
    if (mode == TextDisplayMode.horizontal) {
      return tester
          .widget<SingleChildScrollView>(find.byType(SingleChildScrollView))
          .controller!
          .offset
          .toStringAsFixed(1);
    }
    return tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .whereType<String>()
        .firstWhere((s) => RegExp(r'^\d+ / \d+$').hasMatch(s.trim()));
  }

  /// Draws frames, in real time, until [condition] holds.
  Future<void> drawUntil(
    WidgetTester tester,
    bool Function() condition, {
    void Function()? eachFrame,
  }) async {
    for (var i = 0; i < 1000; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await tester.pump(const Duration(milliseconds: 20));
      eachFrame?.call();
      if (condition()) return;
    }
    fail('timed out');
  }

  /// Draws long enough for loads and page turns to finish.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 40; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  void move(AppLifecycleState state) =>
      TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(state);

  Future<void> background() async {
    move(AppLifecycleState.inactive);
    move(AppLifecycleState.hidden);
    move(AppLifecycleState.paused);
  }

  Future<void> foreground(WidgetTester tester) async {
    move(AppLifecycleState.hidden);
    move(AppLifecycleState.inactive);
    move(AppLifecycleState.resumed);
    await settle(tester);
  }

  for (final mode in TextDisplayMode.values) {
    /// Runs [body] while the last sentence of 1_a sounds, with 2_b and 3_c
    /// stored, both long.
    void testPlayback(
      String name,
      Future<void> Function(WidgetTester tester) body,
    ) => testWidgets('${mode.name}: $name', (tester) async {
      await tester.runAsync(() async {
        h = await PlaybackHarness.withContainer();
        try {
          await h.register();
          h.container.read(readingProgressAutoSaveListenerProvider);
          await h.container.read(displayModeProvider.notifier).setMode(mode);
          await h.container
              .read(ttsContinuousPlaybackProvider.notifier)
              .set(true);
          for (final name in ['1_a', '2_b', '3_c']) {
            await h.storeText(name, lines(name));
          }
          h.open('1_a');
          await pumpPanel(tester);
          await drawUntil(tester, () => shownContent(tester) != null);
          // Followed far into the episode, so the old place would show.
          h.container
              .read(ttsPlaybackSessionProvider)
              .start(lines('1_a'))
              .ignore();
          for (var i = 1; i < 150; i++) {
            await waitUntil(
              () => h.players.isNotEmpty && h.player.played.length == i,
            );
            h.player.finish();
          }
          await drawUntil(tester, () => h.player.played.length == 150);
          await settle(tester);
          await body(tester);
        } finally {
          move(AppLifecycleState.resumed);
          await h.container.read(ttsPlaybackSessionProvider).stop();
          await tester.pumpWidget(const SizedBox());
          await h.dispose();
        }
      });
    });

    /// Expects the viewer to stand where following the current sentence in
    /// the front leads.
    Future<void> expectFollowed(WidgetTester tester) async {
      final shown = position(tester, mode);
      final range = h.container.read(ttsHighlightRangeProvider);
      final highlight = h.container.read(ttsHighlightRangeProvider.notifier);
      highlight.set(const TextRange(start: 0, end: 1));
      await settle(tester);
      expect(position(tester, mode), isNot(shown));
      highlight.set(range);
      await settle(tester);
      expect(shown, position(tester, mode));
    }

    testPlayback('moving on shows the next episode from its beginning', (
      tester,
    ) async {
      final before = position(tester, mode);
      final ranges = <TextRange>{};
      h.player.finish();
      await drawUntil(
        tester,
        () =>
            h.player.played.length == 151 &&
            shownContent(tester) == lines('2_b'),
        eachFrame: () {
          final range = h.container.read(ttsHighlightRangeProvider);
          if (shownContent(tester) == lines('2_b') && range != null) {
            ranges.add(range);
          }
        },
      );
      await settle(tester);

      expect(position(tester, mode), isNot(before));
      expect(
        position(tester, mode),
        mode == TextDisplayMode.horizontal ? '0.0' : startsWith('1 / '),
      );
      expect(h.container.read(ttsHighlightRangeProvider)?.start, 0);
      // Never the last sentence of the episode before.
      expect(ranges.every((r) => r.start == 0), isTrue);
      expect(h.player.isPlaying, isTrue);

      final progress = await h.container
          .read(readingProgressRepositoryProvider)
          .findLatest();
      expect(progress?.fileName, '2_b.txt');
    });

    testPlayback('coming back shows the sentence being read', (tester) async {
      await background();
      // Through 2_b with no frame drawn, and far into 3_c.
      for (var i = 150; i < 390; i++) {
        await waitUntil(() => h.player.played.length == i);
        h.player.finish();
      }
      await waitUntil(() => h.player.played.length == 390);
      await foreground(tester);

      expect(shownContent(tester), lines('3_c'));
      final range = h.container.read(ttsHighlightRangeProvider);
      expect(range?.start, lineStart('3_c', 90));
      expect(h.player.isPlaying, isTrue);
      await expectFollowed(tester);
    });

    testPlayback('a sentence at the same place in the next episode is shown', (
      tester,
    ) async {
      await background();
      for (var i = 150; i < 300; i++) {
        await waitUntil(() => h.player.played.length == i);
        h.player.finish();
      }
      await waitUntil(() => h.player.played.length == 300);
      await foreground(tester);
      expect(shownContent(tester), lines('2_b'));
      await expectFollowed(tester);
    });

    testPlayback('a viewer made while playing shows the sentence, not the '
        'saved position', (tester) async {
      await tester.pumpWidget(const SizedBox());
      for (var i = 150; i < 210; i++) {
        await waitUntil(() => h.player.played.length == i);
        h.player.finish();
      }
      await waitUntil(() => h.player.played.length == 210);
      h.container.read(pendingFileEntryIntentProvider.notifier).clear();
      await h.container
          .read(readingProgressRepositoryProvider)
          .savePosition(
            novelId: 'novel',
            fileName: '2_b.txt',
            bodyOffset: lineStart('2_b', 140),
            bodyHash: BodyPositionMap(parseRubyText(lines('2_b'))).hash,
          );
      await pumpPanel(tester);
      await settle(tester);
      expect(shownContent(tester), lines('2_b'));
      await expectFollowed(tester);
    });
  }
}
