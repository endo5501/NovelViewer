import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_controls_bar.dart';
import 'package:novel_viewer/features/tts/data/now_playing_center.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_now_playing_provider.dart';
import 'package:novel_viewer/features/tts/providers/synthesis_foreground_gate_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_export_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart'
    show ttsModelDirProvider;
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_database_provider.dart';
import 'package:novel_viewer/shared/database/folder_db_key.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../../../../test_utils/fake_file_picker_platform.dart';
import '../../../../test_utils/pump_until.dart';

void main() {
  late SharedPreferences prefs;
  late Directory tempDir;

  setUpAll(() {
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    tempDir = await Directory.systemTemp.createTemp('tts_controls_bar_test_');
  });

  tearDown(() async {
    for (var i = 0; i < 5; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
      try {
        if (tempDir.existsSync()) {
          await tempDir.delete(recursive: true);
        }
        break;
      } on FileSystemException {
        // DB may still be closing, retry
      }
    }
  });

  Future<ProviderContainer> pumpBar(
    WidgetTester tester, {
    required TtsAudioState audioState,
    required TtsPlaybackState playbackState,
    String modelDir = '/tmp/tts_model',
    String content = 'テスト内容',
    bool fileSelected = true,
    bool audioExportSupported = true,
    NowPlayingCenter nowPlayingCenter = const NoNowPlayingCenter(),
    PlatformCapabilities? capabilities,
  }) async {
    final filePath = fileSelected ? '${tempDir.path}/test.txt' : null;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          libraryPathProvider.overrideWithValue('/tmp/test/NovelViewer'),
          ttsAudioStateProvider.overrideWith((ref, _) async => audioState),
          ttsModelDirProvider.overrideWith((ref) => modelDir),
          ttsAudioExportSupportedProvider.overrideWithValue(
            audioExportSupported,
          ),
          nowPlayingCenterProvider.overrideWithValue(nowPlayingCenter),
          if (capabilities != null)
            platformCapabilitiesProvider.overrideWithValue(capabilities),
        ],
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: TtsControlsBar(content: content)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final element = tester.element(find.byType(TtsControlsBar));
    final container = ProviderScope.containerOf(element);

    if (fileSelected) {
      container
          .read(currentDirectoryProvider.notifier)
          .setDirectory(tempDir.path);
      container
          .read(selectedFileProvider.notifier)
          .selectFile(FileEntry(name: 'test.txt', path: filePath!));
    }
    container.read(ttsPlaybackStateProvider.notifier).set(playbackState);
    // Use pump() rather than pumpAndSettle: the waiting/generating states
    // include a CircularProgressIndicator that never settles.
    await tester.pump();
    await tester.pump();

    return container;
  }

  group('TtsControlsBar visibility gating', () {
    testWidgets('hides everything when ttsModelDir is empty', (tester) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
        modelDir: '',
      );
      expect(find.byType(FloatingActionButton), findsNothing);
    });
  });

  group('TtsControlsBar now playing', () {
    testWidgets('playback the bar runs is shown on the lock screen', (
      tester,
    ) async {
      final center = _RecordingNowPlayingCenter();
      final container = await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
        nowPlayingCenter: center,
      );
      expect(center.handler, isNotNull);

      container
          .read(activeStreamingFileProvider.notifier)
          .set('${tempDir.path}/test.txt');
      container
          .read(ttsPlaybackStateProvider.notifier)
          .set(TtsPlaybackState.playing);
      await tester.pump();

      expect(center.updates, 1);
    });

    testWidgets('the foreground gate is watching before any playback', (
      tester,
    ) async {
      final container = await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: true,
          isMacOS: false,
        ),
      );
      // A trip to the background and back before any playback is counted,
      // which it is only if the gate was already watching.
      final binding = TestWidgetsFlutterBinding.instance;
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      expect(
        container.read(synthesisForegroundGateProvider).backgroundCount,
        1,
      );
    });
  });

  testWidgets('the playback shortcut does nothing during a bulk run', (
    tester,
  ) async {
    final container = await pumpBar(
      tester,
      audioState: TtsAudioState.ready,
      playbackState: TtsPlaybackState.stopped,
    );
    container.read(bulkGenerationRunningProvider.notifier).set(true);

    container.read(ttsToggleRequestProvider.notifier).request();
    await tester.pump();

    expect(container.read(activeStreamingFileProvider), isNull);
  });

  group('TtsControlsBar state machine', () {
    testWidgets('(none, stopped): shows edit + play (record_voice_over)', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.none,
        playbackState: TtsPlaybackState.stopped,
      );
      expect(find.byIcon(Icons.edit_note), findsOneWidget);
      expect(find.byIcon(Icons.record_voice_over), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsNothing);
    });

    testWidgets('(ready, stopped): shows edit + play + export + delete', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
      );
      expect(find.byIcon(Icons.edit_note), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.download), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    });

    testWidgets('(ready, stopped) without audio export: no export button', (
      tester,
    ) async {
      // iOS: the LAME encoder has no iOS build (spec tts-audio-export).
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
        audioExportSupported: false,
      );
      expect(find.byIcon(Icons.download), findsNothing);
      expect(find.byIcon(Icons.edit_note), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
    });

    testWidgets('(ready, playing): shows pause + stop only', (tester) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.playing,
      );
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.download), findsNothing);
    });

    testWidgets('(ready, paused): shows resume + stop only', (tester) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.paused,
      );
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byIcon(Icons.pause), findsNothing);
    });

    testWidgets('(ready, waiting): shows pause + stop with spinner', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.waiting,
      );
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsAtLeastNWidgets(1));
    });

    testWidgets('(generating, stopped): shows progress + cancel only', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.generating,
        playbackState: TtsPlaybackState.stopped,
      );
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byIcon(Icons.play_arrow), findsNothing);
      expect(find.byIcon(Icons.pause), findsNothing);
    });

    testWidgets('(generating, playing): shows progress + pause + stop', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.generating,
        playbackState: TtsPlaybackState.playing,
      );
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets('(generating, paused): shows progress + resume + stop', (
      tester,
    ) async {
      await pumpBar(
        tester,
        audioState: TtsAudioState.generating,
        playbackState: TtsPlaybackState.paused,
      );
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.byIcon(Icons.stop), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
    });

    testWidgets(
      '(generating, waiting): shows progress + spinner + pause + stop',
      (tester) async {
        await pumpBar(
          tester,
          audioState: TtsAudioState.generating,
          playbackState: TtsPlaybackState.waiting,
        );
        expect(find.byIcon(Icons.pause), findsOneWidget);
        expect(find.byIcon(Icons.stop), findsOneWidget);
        expect(find.byType(LinearProgressIndicator), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsAtLeastNWidgets(1));
      },
    );
  });

  group('TtsControlsBar export progress indicator', () {
    testWidgets('replaces export icon with circular progress while exporting', (
      tester,
    ) async {
      final container = await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
      );
      container
          .read(ttsExportStateProvider.notifier)
          .set(TtsExportState.exporting);
      await tester.pump();

      expect(find.byIcon(Icons.download), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });

  group('TtsControlsBar export failure', () {
    /// Presses export for an episode of one segment and waits for a message.
    Future<void> export(WidgetTester tester, {Uint8List? audioData}) async {
      final container = await pumpBar(
        tester,
        audioState: TtsAudioState.ready,
        playbackState: TtsPlaybackState.stopped,
      );
      await tester.runAsync(() async {
        final repository = TtsAudioRepository(
          container.read(ttsAudioDatabaseProvider(folderDbKey(tempDir.path))),
        );
        final episodeId = await repository.createEpisode(
          fileName: 'test.txt',
          sampleRate: 24000,
          status: TtsEpisodeStatus.completed,
        );
        await repository.insertSegment(
          episodeId: episodeId,
          segmentIndex: 0,
          text: '文。',
          textOffset: 0,
          textLength: 2,
          audioData: audioData,
        );
        await tester.tap(find.byIcon(Icons.download));
        await pumpUntil(
          tester,
          () => find.byType(SnackBar).evaluate().isNotEmpty,
        );
      });
    }

    testWidgets('says so when there is no audio, without a dialog', (
      tester,
    ) async {
      final picker = FakeFilePickerPlatform()..install();

      await export(tester);

      expect(find.textContaining('エクスポートする音声データがありません'), findsOneWidget);
      expect(picker.saveDialogs, 0);
    });

    testWidgets('says so when the chosen path cannot be written', (
      tester,
    ) async {
      final picker = FakeFilePickerPlatform(
        savePath: '${tempDir.path}/missing/out.mp3',
      )..install();

      await export(tester, audioData: Uint8List(46));

      expect(find.textContaining('エクスポートエラー'), findsOneWidget);
      expect(picker.saveDialogs, 1);
    });
  });
}

class _RecordingNowPlayingCenter implements NowPlayingCenter {
  int updates = 0;
  void Function(NowPlayingCommand command)? handler;

  @override
  Future<void> update({
    required String title,
    required String episode,
    required bool playing,
    required double speed,
  }) async => updates++;

  @override
  Future<void> clear() async {}

  @override
  set onCommand(void Function(NowPlayingCommand command)? handler) =>
      this.handler = handler;
}
