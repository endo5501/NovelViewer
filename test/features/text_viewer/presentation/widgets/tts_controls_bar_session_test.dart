import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_controls_bar.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../../tts/support/playback_harness.dart';
import '../../../tts/support/scripted_tts_isolate.dart';

void main() {
  late PlaybackHarness h;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  /// The bar, under [key] so a test can replace it with a fresh one.
  Future<void> pumpBar(WidgetTester tester, {Key? key}) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: h.container,
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: TtsControlsBar(
              key: key,
              content: PlaybackHarness.textOf('1_a'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Waits in real time for [condition], drawing meanwhile.
  Future<void> until(WidgetTester tester, bool Function() condition) async {
    for (var i = 0; i < 500 && !condition(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      await tester.pump();
    }
    expect(condition(), isTrue);
  }

  void testBar(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, (tester) async {
        await tester.runAsync(() async {
          h = await PlaybackHarness.withContainer();
          h.open('1_a');
          try {
            await body(tester);
          } finally {
            await h.container.read(ttsPlaybackSessionProvider).stop();
            await tester.pumpWidget(const SizedBox());
            await h.dispose();
          }
        });
      });

  testBar('a fresh bar neither stops the playback nor loses control of it', (
    tester,
  ) async {
    await h.store('1_a');
    await pumpBar(tester, key: const ValueKey(1));
    await until(
      tester,
      () => find.byIcon(Icons.play_arrow).evaluate().isNotEmpty,
    );
    await tester.tap(find.byIcon(Icons.play_arrow));
    await until(tester, () => h.players.isNotEmpty && h.player.isPlaying);

    await pumpBar(tester, key: const ValueKey(2));
    await tester.pump();
    expect(h.player.isPlaying, isTrue);
    expect(h.player.isDisposed, isFalse);

    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    expect(h.player.isPlaying, isFalse);
    expect(h.container.read(ttsPlaybackStateProvider), TtsPlaybackState.paused);
  });

  testBar('a failure is shown with its reason, once', (tester) async {
    h.worker = ScriptedTtsIsolate(failures: {'1_a一。': 'engine says no'});
    await pumpBar(tester, key: const ValueKey(1));
    await until(
      tester,
      () => find.byIcon(Icons.record_voice_over).evaluate().isNotEmpty,
    );
    await tester.tap(find.byIcon(Icons.record_voice_over));
    await until(
      tester,
      () => find.textContaining('engine says no').evaluate().isNotEmpty,
    );
    expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
  });

  group('why playback ended before the next episode', () {
    final message = find.textContaining('「第8話」の音声が揃っていない');

    void leave() => h.container
        .read(ttsPlaybackNoticeProvider.notifier)
        .set(const TtsPlaybackNextIncomplete('第8話'));

    void move(AppLifecycleState state) => TestWidgetsFlutterBinding.instance
        .handleAppLifecycleStateChanged(state);

    testBar('is shown at once in front', (tester) async {
      await pumpBar(tester);
      leave();
      await tester.pump();
      expect(message, findsOneWidget);
      expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
    });

    testBar('waits for the reader to come back', (tester) async {
      await pumpBar(tester);
      move(AppLifecycleState.inactive);
      move(AppLifecycleState.hidden);
      move(AppLifecycleState.paused);
      addTearDown(() => move(AppLifecycleState.resumed));
      leave();
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(h.container.read(ttsPlaybackNoticeProvider), isNotNull);

      move(AppLifecycleState.hidden);
      move(AppLifecycleState.inactive);
      move(AppLifecycleState.resumed);
      await tester.pump();
      await tester.pump();
      expect(message, findsOneWidget);
      expect(h.container.read(ttsPlaybackNoticeProvider), isNull);
    });

    testBar('is shown by a bar made after it was left', (tester) async {
      leave();
      await pumpBar(tester);
      await tester.pump();
      expect(message, findsOneWidget);
    });
  });
}
