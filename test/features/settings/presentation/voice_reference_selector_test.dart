import 'dart:io';
import 'dart:typed_data';
import 'package:desktop_drop/desktop_drop.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/presentation/settings_dialog.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:path/path.dart' as p;
import 'package:novel_viewer/features/tts/data/voice_cleanup/voice_cleanup.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/features/tts/providers/voice_cleanup_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../../../test_utils/flutter_secure_storage_mock.dart';
import '../../../test_utils/pump_until.dart';

/// Answers each pick with [paths] and records when the picked copies are
/// released.
class _FakePicker implements VoiceFilePicker {
  _FakePicker(this.paths, {this.onPick});

  final List<String>? paths;
  final void Function(Set<String> extensions)? onPick;
  int releases = 0;

  @override
  Future<List<String>?> pick({required Set<String> extensions}) async {
    onPick?.call(extensions);
    return paths;
  }

  @override
  Future<void> release() async => releases++;
}

void main() {
  late SharedPreferences prefs;
  late Directory tempDir;
  late FlutterSecureStorageMock secureStorageMock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    tempDir = Directory.systemTemp.createTempSync('voice_ref_ui_test_');
    Directory(p.join(tempDir.path, 'NovelViewer')).createSync();
    secureStorageMock = FlutterSecureStorageMock();
    secureStorageMock.install();
  });

  tearDown(() {
    secureStorageMock.uninstall();
    tempDir.deleteSync(recursive: true);
  });

  Widget buildTestWidget({
    PlatformCapabilities? capabilities,
    VoiceFilePicker? pickVoiceFiles,
    List<Override> extraOverrides = const [],
  }) {
    final libraryPath = p.join(tempDir.path, 'NovelViewer');
    return ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue(libraryPath),
        if (capabilities != null)
          platformCapabilitiesProvider.overrideWithValue(capabilities),
        if (pickVoiceFiles != null)
          voiceFilePickerProvider.overrideWithValue(pickVoiceFiles),
        ...extraOverrides,
      ],
      child: const MaterialApp(
        locale: Locale('ja'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SizedBox(width: 800, height: 600, child: SettingsDialog()),
        ),
      ),
    );
  }

  Future<void> navigateToTtsTab(
    WidgetTester tester, {
    PlatformCapabilities? capabilities,
    VoiceFilePicker? pickVoiceFiles,
    List<Override> extraOverrides = const [],
  }) async {
    tester.view.physicalSize = const Size(1200, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.runAsync(() async {
      await tester.pumpWidget(
        buildTestWidget(
          capabilities: capabilities,
          pickVoiceFiles: pickVoiceFiles,
          extraOverrides: extraOverrides,
        ),
      );
      // Drive tab animation so VoiceReferenceSection mounts, then allow
      // real-time file-system I/O scheduled in its initState to settle.
      await tester.pumpAndSettle();
      await tester.tap(find.text('読み上げ'));
      await tester.pumpAndSettle();
      await Future.delayed(const Duration(milliseconds: 300));
    });
    await tester.pumpAndSettle();
  }

  /// Piper-plus TTS addition pushed this widget below the AlertDialog viewport;
  /// scroll it into view before tap/interaction (find-only asserts don't need this).
  Future<void> scrollToVoiceReferenceSelector(WidgetTester tester) async {
    final dropdown = find.byType(DropdownButtonFormField<String>);
    await tester.ensureVisible(dropdown);
  }

  group('Voice reference selector', () {
    testWidgets('displays voice reference dropdown on TTS tab', (tester) async {
      await navigateToTtsTab(tester);

      expect(find.text('リファレンス音声ファイル'), findsOneWidget);
      expect(find.text('なし（デフォルト音声）'), findsOneWidget);
    });

    testWidgets('shows hint when voices directory is empty', (tester) async {
      await navigateToTtsTab(tester);

      expect(find.text('なし（デフォルト音声）'), findsOneWidget);
    });

    testWidgets('lists audio files from voices directory', (tester) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'narrator.mp3')).writeAsStringSync('');
      File(p.join(voicesDir.path, 'sample.wav')).writeAsStringSync('');

      await navigateToTtsTab(tester);
      await scrollToVoiceReferenceSelector(tester);

      // Open dropdown - tap the current value text to open
      final dropdown = find.byType(DropdownButtonFormField<String>);
      expect(dropdown, findsOneWidget);
      await tester.tap(dropdown);
      await tester.pumpAndSettle();

      // Dropdown items appear in an overlay
      expect(find.text('narrator.mp3'), findsWidgets);
      expect(find.text('sample.wav'), findsWidgets);
    });

    testWidgets('displays folder open and refresh buttons', (tester) async {
      await navigateToTtsTab(tester);

      expect(find.byTooltip('voicesフォルダを開く'), findsOneWidget);
      expect(find.byTooltip('ファイル一覧を更新'), findsOneWidget);
    });

    testWidgets('refresh button rescans voices directory', (tester) async {
      await navigateToTtsTab(tester);
      await scrollToVoiceReferenceSelector(tester);

      // Add a file to voices dir
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      if (!voicesDir.existsSync()) voicesDir.createSync();
      File(p.join(voicesDir.path, 'test_voice.wav')).writeAsStringSync('');

      // Tap refresh inside runAsync so file I/O completes
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('ファイル一覧を更新'));
        await tester.pump();
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      // Open dropdown
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(find.text('test_voice.wav'), findsWidgets);
    });

    testWidgets('selecting a file persists the file name', (tester) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'my_voice.wav')).writeAsStringSync('');

      await navigateToTtsTab(tester);
      await scrollToVoiceReferenceSelector(tester);

      // Open dropdown and select file
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('my_voice.wav').last);
      await tester.pumpAndSettle();

      expect(prefs.getString('tts_ref_wav_path'), 'my_voice.wav');
    });

    testWidgets('shows default when saved file no longer exists', (
      tester,
    ) async {
      await prefs.setString('tts_ref_wav_path', 'deleted_file.wav');
      Directory(p.join(tempDir.path, 'voices')).createSync();

      await navigateToTtsTab(tester);

      expect(find.text('なし（デフォルト音声）'), findsOneWidget);
    });

    testWidgets('shows default for a saved file the engine cannot read', (
      tester,
    ) async {
      await prefs.setString('tts_ref_wav_path', 'narrator.ogg');
      final voicesDir = Directory(p.join(tempDir.path, 'voices'))..createSync();
      File(p.join(voicesDir.path, 'narrator.ogg')).writeAsStringSync('');

      await navigateToTtsTab(tester);

      expect(find.text('なし（デフォルト音声）'), findsOneWidget);
      expect(prefs.getString('tts_ref_wav_path'), 'narrator.ogg');
    });
  });

  group('On iOS with Irodori-TTS', () {
    const iOS = PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false);

    Future<void> openOnIOS(
      WidgetTester tester, {
      VoiceFilePicker? pickVoiceFiles,
    }) async {
      await prefs.setString('tts_engine_type', 'irodori');
      await navigateToTtsTab(
        tester,
        capabilities: iOS,
        pickVoiceFiles: pickVoiceFiles,
      );
    }

    testWidgets('offers no recording, folder or drop target', (tester) async {
      await openOnIOS(tester);

      expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
      expect(find.byIcon(Icons.mic), findsNothing);
      expect(find.byTooltip('voicesフォルダを開く'), findsNothing);
      expect(find.byType(DropTarget), findsNothing);
    });

    testWidgets('lists WAVE and MP3 files', (tester) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'))..createSync();
      File(p.join(voicesDir.path, 'narrator.mp3')).writeAsStringSync('');
      File(p.join(voicesDir.path, 'sample.wav')).writeAsStringSync('');

      await openOnIOS(tester);
      await scrollToVoiceReferenceSelector(tester);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();

      expect(find.text('sample.wav'), findsWidgets);
      expect(find.text('narrator.mp3'), findsWidgets);
    });

    testWidgets('picks voice files and adds them to the list', (tester) async {
      final source = File(p.join(tempDir.path, 'picked.wav'))
        ..writeAsStringSync('');
      Set<String>? offered;

      await openOnIOS(
        tester,
        pickVoiceFiles: _FakePicker([
          source.path,
        ], onPick: (extensions) => offered = extensions),
      );
      await scrollToVoiceReferenceSelector(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('voice_pick_files')));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(offered, {'.wav', '.mp3'});
      expect(
        File(p.join(tempDir.path, 'voices', 'picked.wav')).existsSync(),
        isTrue,
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('picked.wav'), findsWidgets);
    });

    testWidgets('a picked file whose name exists is not overwritten', (
      tester,
    ) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'))..createSync();
      final existing = File(p.join(voicesDir.path, 'same.wav'))
        ..writeAsStringSync('original');
      final source = File(p.join(tempDir.path, 'same.wav'))
        ..writeAsStringSync('replacement');

      await openOnIOS(tester, pickVoiceFiles: _FakePicker([source.path]));
      await scrollToVoiceReferenceSelector(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('voice_pick_files')));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(existing.readAsStringSync(), 'original');
      expect(find.byType(SnackBar), findsOneWidget);
    });

    testWidgets('the picked copies are released once added', (tester) async {
      final source = File(p.join(tempDir.path, 'picked.wav'))
        ..writeAsStringSync('');
      final picker = _FakePicker([source.path]);

      await openOnIOS(tester, pickVoiceFiles: picker);
      await scrollToVoiceReferenceSelector(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('voice_pick_files')));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(
        File(p.join(tempDir.path, 'voices', 'picked.wav')).existsSync(),
        isTrue,
      );
      expect(picker.releases, 1);
    });

    testWidgets('cancelling the picker changes nothing', (tester) async {
      await openOnIOS(tester, pickVoiceFiles: _FakePicker(null));
      await scrollToVoiceReferenceSelector(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('voice_pick_files')));
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsNothing);
      expect(Directory(p.join(tempDir.path, 'voices')).listSync(), isEmpty);
    });
  });

  group('On the desktop', () {
    testWidgets('keeps recording, the folder and the drop target, and adds '
        'picking', (tester) async {
      await navigateToTtsTab(
        tester,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: false,
          isMacOS: true,
        ),
      );

      expect(find.byIcon(Icons.mic), findsOneWidget);
      expect(find.byTooltip('voicesフォルダを開く'), findsOneWidget);
      expect(find.byType(DropTarget), findsOneWidget);
      expect(find.byKey(const Key('voice_pick_files')), findsOneWidget);
    });
  });

  group('Drop zone', () {
    testWidgets('voice reference selector is wrapped in DropTarget', (
      tester,
    ) async {
      await navigateToTtsTab(tester);

      expect(find.byType(DropTarget), findsOneWidget);
    });
  });

  group('Rename button', () {
    testWidgets('rename button is hidden when no file is selected', (
      tester,
    ) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();

      await navigateToTtsTab(tester);

      expect(find.byTooltip('ファイル名を変更'), findsNothing);
    });

    testWidgets('rename button is shown when a file is selected', (
      tester,
    ) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'my_voice.wav')).writeAsStringSync('');

      await prefs.setString('tts_ref_wav_path', 'my_voice.wav');

      await navigateToTtsTab(tester);

      expect(find.byTooltip('ファイル名を変更'), findsOneWidget);
    });
  });

  group('Cleanup button', () {
    testWidgets('is hidden when no file is selected', (tester) async {
      Directory(p.join(tempDir.path, 'voices')).createSync();

      await navigateToTtsTab(tester);

      expect(find.byTooltip('参照音声を整音'), findsNothing);
    });

    testWidgets('opens the cleanup dialog for the selected file', (
      tester,
    ) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'my_voice.wav')).writeAsStringSync('');
      await prefs.setString('tts_ref_wav_path', 'my_voice.wav');

      await navigateToTtsTab(tester);
      await scrollToVoiceReferenceSelector(tester);
      await tester.tap(find.byTooltip('参照音声を整音'));
      await tester.pumpAndSettle();

      expect(find.text('参照音声の整音: my_voice.wav'), findsOneWidget);
    });

    testWidgets('selects the saved reference and lists it', (tester) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'my_voice.wav')).writeAsStringSync('orig');
      await prefs.setString('tts_ref_wav_path', 'my_voice.wav');
      final cleanupTemp = Directory(p.join(tempDir.path, 'cleanup'))
        ..createSync();

      await navigateToTtsTab(
        tester,
        extraOverrides: [
          voiceCleanupRunnerProvider.overrideWithValue(
            (path, options) async => CleanupResult(
              wavBytes: Uint8List.fromList([1, 2, 3]),
              summary: const CleanupSummary(
                noiseEstimated: true,
                pauseNoiseDbBefore: -50,
                pauseNoiseDbAfter: -80,
                clicksRemoved: 0,
                secondsBefore: 1,
                secondsAfter: 1,
              ),
            ),
          ),
          voiceCleanupTempDirProvider.overrideWithValue(
            () async => cleanupTemp,
          ),
        ],
      );
      await scrollToVoiceReferenceSelector(tester);
      // Tapped on the real event loop, so that what the section does once
      // the dialog closes (listing the folder again) runs to the end.
      await tester.runAsync(() async {
        await tester.tap(find.byTooltip('参照音声を整音'));
      });
      await tester.pumpAndSettle();
      await tester.tap(find.text('整音する'));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.text('保存'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      // The section lists the folder again once the dialog closes.
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 300)),
      );
      await tester.pumpAndSettle();

      expect(prefs.getString('tts_ref_wav_path'), 'my_voice_clean.wav');
      expect(
        File(p.join(voicesDir.path, 'my_voice_clean.wav')).readAsBytesSync(),
        [1, 2, 3],
      );
      expect(
        File(p.join(voicesDir.path, 'my_voice.wav')).readAsStringSync(),
        'orig',
      );
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('my_voice_clean.wav'), findsWidgets);
    });
  });

  group('Rename dialog', () {
    Future<void> openRenameDialog(WidgetTester tester) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'my_voice.wav')).writeAsStringSync('');
      await prefs.setString('tts_ref_wav_path', 'my_voice.wav');

      await navigateToTtsTab(tester);
      await scrollToVoiceReferenceSelector(tester);
      await tester.tap(find.byTooltip('ファイル名を変更'));
      await tester.pumpAndSettle();
    }

    testWidgets('rename dialog shows current file name without extension', (
      tester,
    ) async {
      await openRenameDialog(tester);

      expect(find.text('ファイル名の変更'), findsOneWidget);
      // Text field should contain the name without extension
      final textField = tester.widget<TextField>(find.byType(TextField).last);
      expect(textField.controller?.text, 'my_voice');
      // Extension label should be visible
      expect(find.text('.wav'), findsOneWidget);
    });

    testWidgets('rename dialog cancel does not rename file', (tester) async {
      await openRenameDialog(tester);

      await tester.tap(find.text('キャンセル'));
      await tester.pumpAndSettle();

      // Dialog should be closed
      expect(find.text('ファイル名の変更'), findsNothing);
      // File should still exist with original name
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      expect(File(p.join(voicesDir.path, 'my_voice.wav')).existsSync(), isTrue);
    });

    testWidgets('rename dialog confirms and renames file', (tester) async {
      await openRenameDialog(tester);

      // Clear and type new name
      final textField = find.byType(TextField).last;
      await tester.enterText(textField, 'renamed_voice');
      await tester.pumpAndSettle();

      await tester.runAsync(() async {
        await tester.tap(find.text('変更'));
        // The setting is stored after the file is renamed.
        await pumpUntil(
          tester,
          () => prefs.getString('tts_ref_wav_path') == 'renamed_voice.wav',
        );
      });
      await tester.pumpAndSettle();

      // File should be renamed
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      expect(
        File(p.join(voicesDir.path, 'my_voice.wav')).existsSync(),
        isFalse,
      );
      expect(
        File(p.join(voicesDir.path, 'renamed_voice.wav')).existsSync(),
        isTrue,
      );
      // Setting should be updated
      expect(prefs.getString('tts_ref_wav_path'), 'renamed_voice.wav');
    });

    testWidgets('rename dialog disables confirm when name already exists', (
      tester,
    ) async {
      final voicesDir = Directory(p.join(tempDir.path, 'voices'));
      voicesDir.createSync();
      File(p.join(voicesDir.path, 'existing.wav')).writeAsStringSync('');

      await openRenameDialog(tester);

      // Type a name that already exists (without extension)
      final textField = find.byType(TextField).last;
      await tester.enterText(textField, 'existing');
      await tester.pumpAndSettle();

      // Error message should be visible
      expect(find.text('同名のファイルが既に存在します'), findsOneWidget);
    });

    testWidgets('rename dialog disables confirm when name is empty', (
      tester,
    ) async {
      await openRenameDialog(tester);

      // Clear the text field
      final textField = find.byType(TextField).last;
      await tester.enterText(textField, '');
      await tester.pumpAndSettle();

      // Confirm button should be disabled (find it and check onPressed)
      final confirmButton = tester.widget<TextButton>(
        find.widgetWithText(TextButton, '変更'),
      );
      expect(confirmButton.onPressed, isNull);
    });
  });
}
