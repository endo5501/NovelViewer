import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/app.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_progress_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_search/providers/text_search_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_controls_bar.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Escape while the speed menu is open.
void main() {
  late SharedPreferences prefs;
  late StateController<int> episode;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  final menu = find.byType(PopupMenuItem<double>);

  Future<ProviderContainer> openMenu(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/library'),
          // Left pending, so that the drawer does not open by itself.
          readingProgressStartupProvider.overrideWith(
            (ref) => Completer<void>().future,
          ),
          ttsSupportedProvider.overrideWithValue(true),
          ttsModelDirProvider.overrideWithValue('/fake/model'),
          ttsAudioStateProvider.overrideWith(
            (ref, _) async => TtsAudioState.ready,
          ),
          fileContentProvider.overrideWith((ref) async {
            final number = ref.watch(_episodeProvider);
            // Long enough to be seen loading, when the bar is taken away.
            await Future<void>.delayed(const Duration(milliseconds: 100));
            return '第$number話の本文です。';
          }),
        ],
        child: const NovelViewerApp(),
      ),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.byType(NovelViewerApp)),
    );
    episode = container.read(_episodeProvider.notifier);
    container
        .read(selectedFileProvider.notifier)
        .selectFile(const FileEntry(name: '1.txt', path: '/library/n/1.txt'));
    container
        .read(ttsPlaybackStateProvider.notifier)
        .set(TtsPlaybackState.playing);
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.0x'));
    await tester.pumpAndSettle();
    expect(menu, findsWidgets);
    return container;
  }

  Future<void> pressEscape(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
  }

  testWidgets('closes the menu, and only the next press stops playback', (
    tester,
  ) async {
    final container = await openMenu(tester);
    await pressEscape(tester);
    expect(menu, findsNothing);
    expect(container.read(ttsStopRequestProvider), 0);

    await pressEscape(tester);
    expect(container.read(ttsStopRequestProvider), 1);
  });

  testWidgets('leaves a search active', (tester) async {
    final container = await openMenu(tester);
    container.read(searchQueryProvider.notifier).setQuery('本文');
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(menu, findsNothing);
    expect(container.read(searchQueryProvider), '本文');
  });

  for (final dismissible in [true, false]) {
    testWidgets(
      'leaves the menu under a dialog alone, dismissible: $dismissible',
      (tester) async {
        final container = await openMenu(tester);
        unawaited(
          showDialog<void>(
            context: tester.element(find.byType(TtsControlsBar)),
            barrierDismissible: dismissible,
            builder: (_) => const AlertDialog(title: Text('別の用件')),
          ),
        );
        await tester.pumpAndSettle();
        await pressEscape(tester);
        expect(find.text('別の用件'), dismissible ? findsNothing : findsOneWidget);
        expect(menu, findsWidgets);
        expect(container.read(ttsStopRequestProvider), 0);
      },
    );
  }

  testWidgets('works as before once the bar was replaced under the menu', (
    tester,
  ) async {
    final container = await openMenu(tester);
    final bar = tester.state(find.byType(TtsControlsBar));
    episode.state++;
    await tester.pump();
    expect(find.byType(TtsControlsBar), findsNothing);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(tester.state(find.byType(TtsControlsBar)), isNot(same(bar)));

    await pressEscape(tester);
    expect(menu, findsNothing);
    expect(container.read(ttsStopRequestProvider), 0);
    await pressEscape(tester);
    expect(container.read(ttsStopRequestProvider), 1);
  });
}

final _episodeProvider = StateProvider<int>((ref) => 1);
