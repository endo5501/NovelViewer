import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/noise_reducer.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/reference_audio.dart';
import 'package:novel_viewer/features/tts/data/voice_cleanup/voice_cleanup.dart';
import 'package:flutter/services.dart';
import 'package:novel_viewer/features/tts/data/voice_reference_service.dart';
import 'package:novel_viewer/features/tts/presentation/voice_cleanup_dialog.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/features/tts/providers/voice_cleanup_providers.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../../../test_utils/pump_until.dart';

/// Answers each cleanup with a completer the test finishes.
class _FakeRunner {
  final calls = <(String, CleanupOptions)>[];
  final pending = <Completer<CleanupResult>>[];

  Future<CleanupResult> call(String path, CleanupOptions options) {
    calls.add((path, options));
    final c = Completer<CleanupResult>();
    pending.add(c);
    return c.future;
  }
}

class _FakePlayer implements TtsAudioPlayer {
  final speeds = <double>[];

  @override
  Future<void> setSpeed(double speed) async => speeds.add(speed);

  final paths = <String>[];
  var plays = 0, stops = 0, disposed = false;
  final _states = StreamController<TtsPlayerState>.broadcast();

  /// When set, the call waits for it.
  Completer<void>? stopGate, loadGate, disposeGate;

  /// When set, the call throws it.
  Object? stopError, loadError;

  @override
  Stream<TtsPlayerState> get playerStateStream => _states.stream;
  @override
  Future<void> setFilePath(String path) async {
    if (loadGate != null) await loadGate!.future;
    if (loadError != null) throw loadError!;
    paths.add(path);
  }

  @override
  Future<void> play() async => plays++;
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {
    stops++;
    if (stopGate != null) await stopGate!.future;
    if (stopError != null) throw stopError!;
  }

  @override
  Future<void> dispose() async {
    if (disposeGate != null) await disposeGate!.future;
    disposed = true;
    await _states.close();
  }
}

/// A voices folder whose move waits for [moveGate] and throws [moveError].
class _GatedService extends VoiceReferenceService {
  _GatedService({required super.libraryPath});

  Completer<void>? moveGate;
  Object? moveError;

  @override
  Future<void> moveVoiceFile(String sourcePath, String targetFileName) async {
    if (moveGate != null) await moveGate!.future;
    if (moveError != null) throw moveError!;
    return super.moveVoiceFile(sourcePath, targetFileName);
  }
}

final _wav = Uint8List.fromList([82, 73, 70, 70, 1, 2, 3, 4]);

CleanupResult _result({
  bool? estimated = true,
  int clicks = 2,
  double before = 7.5,
  double after = 7.5,
}) => CleanupResult(
  wavBytes: _wav,
  summary: CleanupSummary(
    noiseEstimated: estimated,
    pauseNoiseDbBefore: estimated == true ? -59.7 : null,
    pauseNoiseDbAfter: estimated == true ? -76.0 : null,
    clicksRemoved: clicks,
    secondsBefore: before,
    secondsAfter: after,
  ),
);

void main() {
  late Directory root;
  late Directory voices;
  late Directory temp;
  late _FakeRunner runner;
  late _FakePlayer player;
  late _GatedService service;

  setUp(() {
    root = Directory.systemTemp.createTempSync('voice_cleanup_dialog_test');
    Directory(p.join(root.path, 'NovelViewer')).createSync();
    voices = Directory(p.join(root.path, 'voices'))..createSync();
    temp = Directory(p.join(root.path, 'tmp'))..createSync();
    File(p.join(voices.path, 'りりむ.mp3')).writeAsBytesSync([9, 9, 9]);
    File(p.join(voices.path, 'taken.wav')).writeAsBytesSync([1]);
    runner = _FakeRunner();
    player = _FakePlayer();
    service = _GatedService(libraryPath: p.join(root.path, 'NovelViewer'));
  });

  tearDown(() => root.deleteSync(recursive: true));

  /// Opens the dialog for りりむ.mp3 from a button; [saved] receives what it
  /// answers.
  Future<void> open(WidgetTester tester, void Function(String?) saved) async {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          voiceReferenceServiceProvider.overrideWithValue(service),
          voiceCleanupRunnerProvider.overrideWithValue(runner.call),
          voiceCleanupPlayerFactoryProvider.overrideWithValue(() => player),
          voiceCleanupTempDirProvider.overrideWithValue(() async => temp),
        ],
        child: MaterialApp(
          locale: const Locale('ja'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async => saved(
                  await VoiceCleanupDialog.show(
                    context,
                    fileName: 'りりむ.mp3',
                    existingFiles: const ['りりむ.mp3', 'taken.wav'],
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> processWith(WidgetTester tester, CleanupResult result) async {
    await tester.tap(find.text('整音する'));
    await tester.pump();
    runner.pending.last.complete(result);
    await tester.pumpAndSettle();
  }

  bool enabled(WidgetTester tester, String label) {
    final button = tester.widget<ButtonStyleButton>(
      find.ancestor(
        of: find.text(label),
        matching: find.byWidgetPredicate((w) => w is ButtonStyleButton),
      ),
    );
    return button.onPressed != null;
  }

  bool checked(WidgetTester tester, String label) => tester
      .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, label))
      .value!;

  testWidgets('shows the file and the default options', (tester) async {
    await open(tester, (_) {});
    expect(find.text('参照音声の整音: りりむ.mp3'), findsOneWidget);
    expect(checked(tester, '定常ノイズを除去'), isTrue);
    expect(checked(tester, '口の音（クリック）を除去'), isTrue);
    expect(checked(tester, '前後の無音をトリム'), isFalse);
    final strength = tester.widget<SegmentedButton<NoiseReductionStrength>>(
      find.byType(SegmentedButton<NoiseReductionStrength>),
    );
    expect(strength.selected, {NoiseReductionStrength.strong});
  });

  testWidgets('processes the selected file with the chosen options', (
    tester,
  ) async {
    await open(tester, (_) {});
    await tester.tap(find.text('前後の無音をトリム'));
    await tester.tap(find.text('中'));
    await tester.pump();
    await processWith(tester, _result());
    expect(runner.calls.single.$1, p.join(voices.path, 'りりむ.mp3'));
    expect(
      runner.calls.single.$2,
      const CleanupOptions(
        strength: NoiseReductionStrength.medium,
        trimSilence: true,
      ),
    );
  });

  testWidgets('shows progress while processing', (tester) async {
    await open(tester, (_) {});
    await tester.tap(find.text('整音する'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('整音中...'), findsOneWidget);
    runner.pending.last.complete(_result());
    await tester.pumpAndSettle();
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('summarises the result', (tester) async {
    await open(tester, (_) {});
    await processWith(tester, _result(before: 7.5, after: 7.2));
    expect(find.text('間のノイズ: -59.7 dB → -76.0 dB'), findsOneWidget);
    expect(find.text('除去したクリック: 2 個'), findsOneWidget);
    expect(find.text('長さ: 7.50 秒 → 7.20 秒'), findsOneWidget);
  });

  testWidgets('says when the noise could not be estimated', (tester) async {
    await open(tester, (_) {});
    await processWith(tester, _result(estimated: false));
    expect(find.textContaining('推定できませんでした'), findsOneWidget);
  });

  testWidgets('plays the original and the processed audio', (tester) async {
    await open(tester, (_) {});
    expect(enabled(tester, '整音後'), isFalse);
    await processWith(tester, _result());

    await tester.tap(find.text('元の音声'));
    await tester.pumpAndSettle();
    expect(player.paths.last, p.join(voices.path, 'りりむ.mp3'));

    await tester.tap(find.text('整音後'));
    await tester.pumpAndSettle();
    final processed = player.paths.last;
    expect(p.isWithin(temp.path, processed), isTrue);
    expect(File(processed).readAsBytesSync(), _wav);
    expect(player.plays, 2);
  });

  testWidgets('changing an option takes the processed audio away', (
    tester,
  ) async {
    await open(tester, (_) {});
    await processWith(tester, _result());
    expect(enabled(tester, '整音後'), isTrue);
    expect(enabled(tester, '保存'), isTrue);

    await tester.tap(find.text('弱'));
    await tester.pumpAndSettle();
    expect(enabled(tester, '整音後'), isFalse);
    expect(enabled(tester, '保存'), isFalse);
    expect(find.text('設定が変わりました。もう一度「整音する」を押してください'), findsOneWidget);
  });

  testWidgets('offers the original name with _clean to save under', (
    tester,
  ) async {
    await open(tester, (_) {});
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'りりむ_clean');
    expect(find.text('.wav'), findsOneWidget);
  });

  testWidgets('refuses a name already in the folder', (tester) async {
    await open(tester, (_) {});
    await processWith(tester, _result());
    await tester.enterText(find.byType(TextField), 'taken');
    await tester.pumpAndSettle();
    expect(find.text('同名のファイルが既に存在します'), findsOneWidget);
    expect(enabled(tester, '保存'), isFalse);
  });

  testWidgets('saves a new reference and leaves the original as it was', (
    tester,
  ) async {
    String? saved = 'not answered';
    await open(tester, (name) => saved = name);
    await processWith(tester, _result());
    await tester.runAsync(() async {
      await tester.tap(find.text('保存'));
      await pumpUntil(tester, () => saved == 'りりむ_clean.wav');
    });
    await tester.pumpAndSettle();
    expect(saved, 'りりむ_clean.wav');
    expect(File(p.join(voices.path, 'りりむ_clean.wav')).readAsBytesSync(), _wav);
    expect(File(p.join(voices.path, 'りりむ.mp3')).readAsBytesSync(), [9, 9, 9]);
    expect(temp.listSync(), isEmpty);
  });

  testWidgets('leaves no temporary file behind when closed', (tester) async {
    String? saved = 'not answered';
    await open(tester, (name) => saved = name);
    await processWith(tester, _result());
    expect(temp.listSync(), isNotEmpty);
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(saved, isNull);
    expect(temp.listSync(), isEmpty);
    expect(player.disposed, isTrue);
  });

  testWidgets('writes nothing when closed while processing', (tester) async {
    await open(tester, (_) {});
    await tester.tap(find.text('整音する'));
    await tester.pump();
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    runner.pending.last.complete(_result());
    await tester.pumpAndSettle();
    expect(temp.listSync(), isEmpty);
    expect(voices.listSync().map((e) => p.basename(e.path)).toSet(), {
      'りりむ.mp3',
      'taken.wav',
    });
  });

  testWidgets('says when MP3 cannot be decoded in this build', (tester) async {
    await open(tester, (_) {});
    await tester.tap(find.text('整音する'));
    await tester.pump();
    runner.pending.last.completeError(
      const UnsupportedReferenceAudioException(
        'りりむ.mp3',
        'liblame_enc_ffi.dylib is missing',
        problem: ReferenceAudioProblem.mp3DecoderUnavailable,
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('このビルドでは MP3 をデコードできないため、りりむ.mp3 は整音できません'),
      findsOneWidget,
    );
    expect(temp.listSync(), isEmpty);
  });

  testWidgets('names the file and the reason for an unsupported format', (
    tester,
  ) async {
    await open(tester, (_) {});
    await tester.tap(find.text('整音する'));
    await tester.pump();
    runner.pending.last.completeError(
      const UnsupportedReferenceAudioException(
        'りりむ.mp3',
        '8-bit PCM is not supported',
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('りりむ.mp3 は整音できません: 8-bit PCM is not supported'),
      findsOneWidget,
    );
  });

  group('while saving', () {
    testWidgets('cannot be closed, and keeps the name it saves under', (
      tester,
    ) async {
      String? saved = 'not answered';
      await open(tester, (name) => saved = name);
      await processWith(tester, _result());
      service.moveGate = Completer<void>();
      await tester.tap(find.text('保存'));
      await tester.pump();

      expect(enabled(tester, 'キャンセル'), isFalse);
      expect(tester.widget<TextField>(find.byType(TextField)).enabled, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('参照音声の整音: りりむ.mp3'), findsOneWidget);

      await tester.runAsync(() async {
        service.moveGate!.complete();
        await pumpUntil(tester, () => saved == 'りりむ_clean.wav');
      });
      await tester.pumpAndSettle();
      expect(saved, 'りりむ_clean.wav');
    });

    testWidgets('an unexpected failure is shown and saving can be retried', (
      tester,
    ) async {
      await open(tester, (_) {});
      await processWith(tester, _result());
      service.moveError = Exception('disk on fire');
      await tester.tap(find.text('保存'));
      await tester.pumpAndSettle();
      expect(find.textContaining('disk on fire'), findsOneWidget);
      expect(enabled(tester, '保存'), isTrue);
      expect(enabled(tester, 'キャンセル'), isTrue);
    });

    testWidgets('a player that fails to stop does not stop the save', (
      tester,
    ) async {
      String? saved = 'not answered';
      await open(tester, (name) => saved = name);
      await processWith(tester, _result());
      player.stopError = StateError('player gone');
      await tester.runAsync(() async {
        await tester.tap(find.text('保存'));
        await pumpUntil(tester, () => saved == 'りりむ_clean.wav');
      });
      await tester.pumpAndSettle();
      expect(saved, 'りりむ_clean.wav');
    });
  });

  testWidgets('a player that fails to stop does not stop processing', (
    tester,
  ) async {
    await open(tester, (_) {});
    player.stopError = StateError('player gone');
    await processWith(tester, _result());
    expect(find.text('除去したクリック: 2 個'), findsOneWidget);
  });

  testWidgets('a playback failure is shown', (tester) async {
    await open(tester, (_) {});
    player.loadError = Exception('cannot open');
    await tester.tap(find.text('元の音声'));
    await tester.pumpAndSettle();
    expect(find.textContaining('cannot open'), findsOneWidget);
  });

  testWidgets('Stop pressed while a file loads keeps it from playing', (
    tester,
  ) async {
    await open(tester, (_) {});
    player.loadGate = Completer<void>();
    await tester.tap(find.text('元の音声'));
    await tester.pump();
    await tester.tap(find.text('停止'));
    await tester.pump();
    player.loadGate!.complete();
    await tester.pumpAndSettle();
    expect(player.plays, 0);
  });

  testWidgets('closing while the player stops before processing is safe', (
    tester,
  ) async {
    await open(tester, (_) {});
    player.stopGate = Completer<void>();
    await tester.tap(find.text('整音する'));
    await tester.pump();
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    player.stopGate!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(runner.calls, isEmpty);
  });

  testWidgets('deletes the processed file only once the player let it go', (
    tester,
  ) async {
    await open(tester, (_) {});
    await processWith(tester, _result());
    await tester.tap(find.text('整音後'));
    await tester.pumpAndSettle();
    final processed = player.paths.last;

    player.disposeGate = Completer<void>();
    await tester.tap(find.text('キャンセル'));
    await tester.pumpAndSettle();
    expect(File(processed).existsSync(), isTrue);

    player.disposeGate!.complete();
    await tester.pumpAndSettle();
    expect(File(processed).existsSync(), isFalse);
  });

  testWidgets('an option change deletes the file once playback stopped', (
    tester,
  ) async {
    await open(tester, (_) {});
    await processWith(tester, _result());
    await tester.tap(find.text('整音後'));
    await tester.pumpAndSettle();
    final processed = player.paths.last;

    player.stopGate = Completer<void>();
    await tester.tap(find.text('弱'));
    await tester.pump();
    expect(File(processed).existsSync(), isTrue);

    player.stopGate!.complete();
    await tester.pumpAndSettle();
    expect(File(processed).existsSync(), isFalse);
  });
}
