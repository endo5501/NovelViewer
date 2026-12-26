import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/text_viewer_panel.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/text_content_renderer.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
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

  final speedButton = find.byTooltip('再生速度');

  /// Lets a menu open or close. The waiting state never settles.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<ProviderContainer> pumpViewer(
    WidgetTester tester, {
    TtsAudioState audio = TtsAudioState.ready,
    required TtsPlaybackState playback,
    double width = 600,
    bool withBar = true,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/tmp/test/NovelViewer'),
          fileContentProvider.overrideWith((ref) async => 'テスト小説の内容です。' * 200),
          ttsSupportedProvider.overrideWithValue(true),
          ttsModelDirProvider.overrideWithValue('/fake/model'),
          ttsAudioStateProvider.overrideWith((ref, _) async => audio),
        ],
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: width,
                child: withBar ? const TextViewerPanel() : null,
              ),
            ),
          ),
        ),
      ),
    );
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold)),
    );
    container
        .read(selectedFileProvider.notifier)
        .selectFile(
          const FileEntry(
            name: '001.txt',
            path: '/tmp/test/NovelViewer/001.txt',
          ),
        );
    container.read(ttsPlaybackStateProvider.notifier).set(playback);
    await settle(tester);
    return container;
  }

  for (final playback in [
    TtsPlaybackState.playing,
    TtsPlaybackState.paused,
    TtsPlaybackState.waiting,
  ]) {
    for (final audio in [TtsAudioState.ready, TtsAudioState.generating]) {
      testWidgets(
        'the speed is shown left of the other buttons: $audio, $playback',
        (tester) async {
          await pumpViewer(tester, audio: audio, playback: playback);
          expect(
            find.descendant(of: speedButton, matching: find.text('1.0x')),
            findsOneWidget,
          );
          final next = find.byIcon(
            playback == TtsPlaybackState.paused
                ? Icons.play_arrow
                : Icons.pause,
          );
          expect(
            tester.getRect(speedButton).right,
            lessThan(tester.getRect(next).left),
          );
        },
      );
    }
  }

  for (final audio in TtsAudioState.values) {
    testWidgets('no speed is shown while stopped: $audio', (tester) async {
      await pumpViewer(
        tester,
        audio: audio,
        playback: TtsPlaybackState.stopped,
      );
      expect(speedButton, findsNothing);
    });
  }

  testWidgets('a choice is taken up and marked', (tester) async {
    final container = await pumpViewer(
      tester,
      playback: TtsPlaybackState.playing,
    );
    await tester.tap(speedButton);
    await settle(tester);
    for (final speed in ['1.0x', '1.25x', '1.5x', '1.75x', '2.0x']) {
      expect(find.widgetWithText(PopupMenuItem<double>, speed), findsOneWidget);
    }
    Finder marked(String speed) => find.descendant(
      of: find.widgetWithText(PopupMenuItem<double>, speed),
      matching: find.byIcon(Icons.check),
    );
    expect(marked('1.0x'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);

    await tester.tap(find.widgetWithText(PopupMenuItem<double>, '1.5x'));
    await settle(tester);
    expect(container.read(ttsPlaybackSpeedProvider), 1.5);
    expect(find.byType(PopupMenuItem<double>), findsNothing);
    expect(
      find.descendant(of: speedButton, matching: find.text('1.5x')),
      findsOneWidget,
    );

    await tester.tap(speedButton);
    await settle(tester);
    expect(marked('1.5x'), findsOneWidget);
    expect(find.byIcon(Icons.check), findsOneWidget);
  });

  testWidgets('a press outside closes the menu and nothing more', (
    tester,
  ) async {
    final container = await pumpViewer(
      tester,
      playback: TtsPlaybackState.playing,
    );
    await tester.tap(speedButton);
    await settle(tester);
    expect(find.byType(PopupMenuItem<double>), findsWidgets);
    await tester.tapAt(const Offset(20, 20));
    await settle(tester);
    expect(find.byType(PopupMenuItem<double>), findsNothing);
    expect(container.read(ttsPlaybackSpeedProvider), 1.0);
    expect(container.read(ttsStopRequestProvider), 0);
  });

  testWidgets('a choice counts though the bar has gone meanwhile', (
    tester,
  ) async {
    final container = await pumpViewer(
      tester,
      playback: TtsPlaybackState.playing,
    );
    await tester.tap(speedButton);
    await settle(tester);
    await pumpViewer(
      tester,
      playback: TtsPlaybackState.playing,
      withBar: false,
    );
    expect(speedButton, findsNothing);
    await tester.tap(find.widgetWithText(PopupMenuItem<double>, '1.75x'));
    await settle(tester);
    expect(container.read(ttsPlaybackSpeedProvider), 1.75);
  });

  testWidgets('every control fits a viewer 320 wide', (tester) async {
    for (final playback in TtsPlaybackState.values) {
      for (final audio in TtsAudioState.values) {
        await tester.pumpWidget(const SizedBox());
        await pumpViewer(tester, audio: audio, playback: playback, width: 320);
        expect(tester.takeException(), isNull, reason: '$audio, $playback');
        final buttons = find.byType(FloatingActionButton);
        expect(buttons, findsWidgets);
        for (var i = 0; i < buttons.evaluate().length; i++) {
          final rect = tester.getRect(buttons.at(i));
          expect(rect.left, greaterThanOrEqualTo(0), reason: '$audio');
          expect(rect.right, lessThanOrEqualTo(320), reason: '$audio');
        }
      }
    }
    await tester.pumpWidget(const SizedBox());
    await pumpViewer(
      tester,
      audio: TtsAudioState.generating,
      playback: TtsPlaybackState.waiting,
      width: 320,
    );
    expect(
      tester.getRect(find.byType(CircularProgressIndicator)).left,
      greaterThanOrEqualTo(0),
    );
    expect(
      tester.getSize(find.byType(LinearProgressIndicator)).width,
      greaterThan(60),
    );
  });

  testWidgets('the text beside the bar can still be pressed', (tester) async {
    await pumpViewer(tester, playback: TtsPlaybackState.playing);
    final beside = Offset(40, tester.getCenter(speedButton).dy);
    final renderer = tester.renderObject(find.byType(TextContentRenderer));
    expect(
      tester.hitTestOnBinding(beside).path.map((e) => e.target),
      contains(renderer),
    );
  });
}
