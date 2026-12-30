import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/presentation/sections/irodori_settings_section.dart';
import 'package:novel_viewer/features/settings/presentation/settings_dialog.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/irodori_model.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/providers/irodori_model_download_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../../../test_utils/flutter_secure_storage_mock.dart';
import '../../../test_utils/pump_until.dart';

/// Widget tests for `IrodoriSettingsSection`: the engine selector, section
/// visibility switching and the model download states.
void main() {
  late SharedPreferences prefs;
  late Directory tempDir;
  late FlutterSecureStorageMock secureStorageMock;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    tempDir = Directory.systemTemp.createTempSync('irodori_section_test_');
    Directory(p.join(tempDir.path, 'NovelViewer')).createSync();
    secureStorageMock = FlutterSecureStorageMock();
    secureStorageMock.install();
  });

  tearDown(() {
    secureStorageMock.uninstall();
    tempDir.deleteSync(recursive: true);
  });

  Widget buildTestWidget({
    http.Client? httpClient,
    List<int>? expectedModel,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
  }) {
    final libraryPath = p.join(tempDir.path, 'NovelViewer');
    return ProviderScope(
      overrides: [
        if (capabilities != null)
          platformCapabilitiesProvider.overrideWithValue(capabilities),
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue(libraryPath),
        if (httpClient != null)
          httpClientProvider.overrideWithValue(httpClient),
        // The real model is 1.76 GB; tests that exercise a real download or
        // completion state name the bytes their fixture serves instead.
        if (expectedModel != null)
          irodoriExpectedFileProvider.overrideWithValue((
            size: expectedModel.length,
            sha256: sha256.convert(expectedModel).toString(),
          )),
        // Cases that only care how a byte total is *rendered* inject it here.
        // Writing a real multi-gigabyte file to read its length back costs
        // ~8 bytes of RSS per byte of file in the VM (a 2 GB file needs a
        // 2e9-element List, i.e. ~16 GB), which pages a 16 GB CI runner to a
        // standstill. The filesystem summation itself is covered by
        // irodori_model_download_service_test.
        if (legacyAssets != null)
          irodoriLegacyAssetsProvider.overrideWithValue(legacyAssets),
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

  Future<AppLocalizations> openTtsTab(
    WidgetTester tester, {
    http.Client? httpClient,
    List<int>? expectedModel,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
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
          httpClient: httpClient,
          expectedModel: expectedModel,
          legacyAssets: legacyAssets,
          capabilities: capabilities,
        ),
      );
    });
    await tester.pumpAndSettle();
    final l10n = AppLocalizations.of(
      tester.element(find.byType(SettingsDialog)),
    )!;
    await tester.tap(find.text(l10n.settings_ttsTabLabel));
    await tester.pumpAndSettle();
    await tester.runAsync(
      () => Future.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    return l10n;
  }

  Future<AppLocalizations> selectIrodoriEngine(
    WidgetTester tester, {
    http.Client? httpClient,
    List<int>? expectedModel,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
  }) async {
    final l10n = await openTtsTab(
      tester,
      httpClient: httpClient,
      expectedModel: expectedModel,
      legacyAssets: legacyAssets,
      capabilities: capabilities,
    );
    await tester.tap(find.text('Irodori-TTS'));
    await tester.pumpAndSettle();
    return l10n;
  }

  group('Engine selector', () {
    testWidgets('shows two segments: Irodori-TTS, Piper', (tester) async {
      await openTtsTab(tester);

      expect(find.byType(SegmentedButton<TtsEngineType>), findsOneWidget);
      expect(find.text('Piper'), findsOneWidget);
      expect(find.text('Irodori-TTS'), findsOneWidget);
    });

    testWidgets('selecting Irodori-TTS updates the provider', (tester) async {
      await openTtsTab(tester);

      await tester.tap(find.text('Irodori-TTS'));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsDialog)),
      );
      expect(container.read(ttsEngineTypeProvider), TtsEngineType.irodori);
    });
  });

  group('Section visibility', () {
    testWidgets(
      'selecting Irodori shows IrodoriSettingsSection and voice reference, '
      'hides piper settings',
      (tester) async {
        final l10n = await selectIrodoriEngine(tester);

        // Irodori-specific controls are visible.
        expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
        // Nothing about the model is left to adjust.
        expect(find.byType(Slider), findsNothing);
        // Shared voice reference selector is shown.
        expect(find.text(l10n.settings_referenceAudioLabel), findsOneWidget);

        // piper-specific settings are hidden.
        expect(
          find.textContaining(l10n.settings_piperLengthScale),
          findsNothing,
        );
        expect(
          find.textContaining(l10n.settings_piperNoiseScale),
          findsNothing,
        );
        expect(find.textContaining(l10n.settings_piperNoiseW), findsNothing);
      },
    );

    testWidgets('selecting Piper hides Irodori settings', (tester) async {
      await selectIrodoriEngine(tester);
      expect(find.byType(IrodoriSettingsSection), findsOneWidget);

      await tester.tap(find.text('Piper'));
      await tester.pumpAndSettle();

      expect(find.byType(IrodoriSettingsSection), findsNothing);
    });
  });

  group('Model download section', () {
    testWidgets('shows download button in idle state', (tester) async {
      final l10n = await selectIrodoriEngine(tester);

      expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
    });

    testWidgets('iOS reports the model once it is present', (tester) async {
      final modelDir = Directory(
        p.join(tempDir.path, 'models', IrodoriModel.dirName),
      )..createSync(recursive: true);
      File(
        p.join(modelDir.path, IrodoriModel.fileName),
      ).writeAsBytesSync(List.filled(5, 0));

      final l10n = await selectIrodoriEngine(
        tester,
        expectedModel: List.filled(5, 0),
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: true,
          isMacOS: false,
        ),
      );

      expect(
        find.textContaining(l10n.settings_irodoriDownloaded),
        findsOneWidget,
      );
    });

    testWidgets('shows completed status when models already exist', (
      tester,
    ) async {
      final modelsDir = p.join(tempDir.path, 'models');
      final modelDir = Directory(p.join(modelsDir, IrodoriModel.dirName))
        ..createSync(recursive: true);
      File(
        p.join(modelDir.path, IrodoriModel.fileName),
      ).writeAsBytesSync(List.filled(5, 0));

      final l10n = await selectIrodoriEngine(
        tester,
        expectedModel: List.filled(5, 0),
      );

      expect(
        find.textContaining(l10n.settings_irodoriDownloaded),
        findsOneWidget,
      );
    });

    testWidgets('a retired model alone still offers the download', (
      tester,
    ) async {
      final retired =
          File(
              p.join(
                tempDir.path,
                'models',
                'Irodori-TTS-v5-Small-GGUF',
                'Irodori-TTS-1.3B-v5-Q8_0.gguf',
              ),
            )
            ..createSync(recursive: true)
            ..writeAsBytesSync([1, 2, 3]);

      final l10n = await selectIrodoriEngine(
        tester,
        expectedModel: const [1, 2, 3],
      );

      expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
      expect(retired.existsSync(), isTrue);
    });

    testWidgets('starts download when button is pressed', (tester) async {
      final mockClient = MockClient.streaming((request, _) async {
        return http.StreamedResponse(
          Stream.value([1, 2, 3]),
          200,
          contentLength: 3,
        );
      });

      final l10n = await selectIrodoriEngine(
        tester,
        httpClient: mockClient,
        expectedModel: const [1, 2, 3],
      );

      await tester.runAsync(() async {
        await tester.tap(find.text(l10n.settings_modelDataDownload));
        // The download writes a file and starts an isolate to hash it.
        await pumpUntil(
          tester,
          () => find
              .textContaining(l10n.settings_irodoriDownloaded)
              .evaluate()
              .isNotEmpty,
        );
      });
      await tester.pumpAndSettle();

      expect(
        find.textContaining(l10n.settings_irodoriDownloaded),
        findsOneWidget,
      );
    });

    testWidgets(
      'shows a cancel button while downloading, and tapping it returns '
      'to the idle (download) state',
      (tester) async {
        final chunkController = StreamController<List<int>>();
        final mockClient = MockClient.streaming((request, _) async {
          return http.StreamedResponse(
            chunkController.stream,
            200,
            contentLength: 100,
          );
        });

        final l10n = await selectIrodoriEngine(tester, httpClient: mockClient);

        await tester.runAsync(() async {
          await tester.tap(find.text(l10n.settings_modelDataDownload));
          // Until the download awaits the (empty, still-open) response stream.
          await pumpUntil(
            tester,
            () =>
                chunkController.hasListener &&
                find.text(l10n.common_cancelButton).evaluate().isNotEmpty,
          );
        });
        await tester.pumpAndSettle();

        expect(find.text(l10n.common_cancelButton), findsOneWidget);

        // Cancellation is only observed once the download's stream loop wakes
        // up on a chunk (or close), same as the service-level cancel test —
        // so the tap, the wake-up chunk, and the close all happen inside a
        // single runAsync call (a second, separate runAsync call while one is
        // still pending is rejected by the test framework).
        await tester.runAsync(() async {
          await tester.tap(find.text(l10n.common_cancelButton));
          chunkController.add(List.filled(10, 0));
          await pumpUntil(
            tester,
            () => find
                .text(l10n.settings_modelDataDownload)
                .evaluate()
                .isNotEmpty,
          );
          await chunkController.close();
        });
        await tester.pumpAndSettle();

        expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
        expect(find.text(l10n.common_cancelButton), findsNothing);
      },
    );

    testWidgets('shows error with retry on download failure', (tester) async {
      final mockClient = MockClient.streaming((request, _) async {
        return http.StreamedResponse(Stream.value([]), 404);
      });

      final l10n = await selectIrodoriEngine(tester, httpClient: mockClient);

      await tester.runAsync(() async {
        await tester.tap(find.text(l10n.settings_modelDataDownload));
        await pumpUntil(
          tester,
          () => find.text(l10n.settings_retryButton).evaluate().isNotEmpty,
        );
      });
      await tester.pumpAndSettle();

      expect(find.text(l10n.settings_retryButton), findsOneWidget);
    });
  });

  group('IrodoriSettingsSection - legacy assets', () {
    testWidgets('no cleanup offer when no legacy assets are present', (
      tester,
    ) async {
      await selectIrodoriEngine(tester);
      expect(
        find.byKey(const Key('irodori_delete_legacy_assets')),
        findsNothing,
      );
    });

    testWidgets('offers cleanup with the reclaimable size when legacy assets '
        'exist', (tester) async {
      final modelsDir = p.join(tempDir.path, 'models');
      for (final name in [
        'Irodori-TTS-600M-v3-VoiceDesign',
        'llm-jp-3-150m',
        'Semantic-DACVAE-Japanese-32dim',
      ]) {
        final dir = Directory(p.join(modelsDir, name))
          ..createSync(recursive: true);
        File(
          p.join(dir.path, 'blob.bin'),
        ).writeAsBytesSync(List.filled(1024, 0));
      }

      final l10n = await selectIrodoriEngine(tester);

      expect(
        find.byKey(const Key('irodori_delete_legacy_assets')),
        findsOneWidget,
      );
      expect(
        find.textContaining(l10n.settings_irodoriLegacyAssetsFound),
        findsOneWidget,
      );
    });

    testWidgets('deleting asks for confirmation first', (tester) async {
      final modelsDir = p.join(tempDir.path, 'models');
      final dir = Directory(p.join(modelsDir, 'llm-jp-3-150m'))
        ..createSync(recursive: true);
      File(
        p.join(dir.path, 'tokenizer.json'),
      ).writeAsBytesSync(List.filled(1024, 0));

      await selectIrodoriEngine(tester);
      await tester.ensureVisible(
        find.byKey(const Key('irodori_delete_legacy_assets')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('irodori_delete_legacy_assets')));
      await tester.pumpAndSettle();

      // ~2.9 GB is not recoverable, so a single mis-tap must not delete it.
      expect(
        find.byKey(const Key('irodori_delete_legacy_confirm_dialog')),
        findsOneWidget,
      );
      expect(dir.existsSync(), isTrue);
    });

    testWidgets('dismissing the confirmation keeps the assets', (tester) async {
      final modelsDir = p.join(tempDir.path, 'models');
      final dir = Directory(p.join(modelsDir, 'llm-jp-3-150m'))
        ..createSync(recursive: true);
      File(
        p.join(dir.path, 'tokenizer.json'),
      ).writeAsBytesSync(List.filled(1024, 0));

      final l10n = await selectIrodoriEngine(tester);
      await tester.ensureVisible(
        find.byKey(const Key('irodori_delete_legacy_assets')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('irodori_delete_legacy_assets')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(l10n.common_cancelButton).last);
      await tester.pumpAndSettle();

      expect(dir.existsSync(), isTrue);
    });

    testWidgets('confirming deletes the assets', (tester) async {
      final modelsDir = p.join(tempDir.path, 'models');
      final dir = Directory(p.join(modelsDir, 'llm-jp-3-150m'))
        ..createSync(recursive: true);
      File(
        p.join(dir.path, 'tokenizer.json'),
      ).writeAsBytesSync(List.filled(1024, 0));

      await selectIrodoriEngine(tester);
      await tester.ensureVisible(
        find.byKey(const Key('irodori_delete_legacy_assets')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('irodori_delete_legacy_assets')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(
          find.byKey(const Key('irodori_delete_legacy_confirm')),
        );
        await pumpUntil(tester, () => !dir.existsSync());
      });
      await tester.pumpAndSettle();

      expect(dir.existsSync(), isFalse);
    });

    testWidgets('an empty leftover directory still offers cleanup', (
      tester,
    ) async {
      // A partial delete can leave the directory with no files at all; it
      // frees 0 bytes but must stay reachable.
      final modelsDir = p.join(tempDir.path, 'models');
      Directory(p.join(modelsDir, 'llm-jp-3-150m')).createSync(recursive: true);

      await selectIrodoriEngine(tester);

      expect(
        find.byKey(const Key('irodori_delete_legacy_assets')),
        findsOneWidget,
      );
    });

    testWidgets('reports the size in decimal GB', (tester) async {
      // 2,000,000,000 bytes is 2.00 GB decimal but 1.86 GiB; the spec quotes
      // the model sizes in decimal GB, so the UI must match. The total is
      // injected rather than written to disk — see buildTestWidget.
      await selectIrodoriEngine(
        tester,
        legacyAssets: (present: true, bytes: 2000000000),
      );

      expect(find.textContaining('2.00 GB'), findsOneWidget);
    });
  });
}
