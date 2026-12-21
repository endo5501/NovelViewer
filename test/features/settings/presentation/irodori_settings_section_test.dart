import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/settings/presentation/settings_dialog.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_variant.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/providers/irodori_model_download_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:novel_viewer/shared/platform/platform_capabilities.dart';
import 'package:novel_viewer/shared/providers/platform_capabilities_provider.dart';

import '../../../test_utils/flutter_secure_storage_mock.dart';
import '../../../test_utils/pump_until.dart';

/// Widget tests for `IrodoriSettingsSection` (tasks 7.1/7.2 of
/// add-irodori-tts-engine): the 3-value engine selector, section visibility
/// switching, model download states and parameter sliders.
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
    Map<IrodoriModelVariant, int>? expectedFileSizes,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
    List<IrodoriModelVariant>? variants,
  }) {
    final libraryPath = p.join(tempDir.path, 'NovelViewer');
    return ProviderScope(
      overrides: [
        if (capabilities != null)
          platformCapabilitiesProvider.overrideWithValue(capabilities),
        if (variants != null)
          supportedIrodoriVariantsProvider.overrideWithValue(variants),
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue(libraryPath),
        if (httpClient != null)
          httpClientProvider.overrideWithValue(httpClient),
        // Real manifest entries are multi-hundred-megabyte-to-gigabyte
        // constants; tests that exercise a real download/completion state
        // override this with small sizes matching their fixture bytes.
        if (expectedFileSizes != null)
          irodoriExpectedFileSizesProvider.overrideWithValue(expectedFileSizes),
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
    Map<IrodoriModelVariant, int>? expectedFileSizes,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
    List<IrodoriModelVariant>? variants,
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
          expectedFileSizes: expectedFileSizes,
          legacyAssets: legacyAssets,
          capabilities: capabilities,
          variants: variants,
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
    Map<IrodoriModelVariant, int>? expectedFileSizes,
    IrodoriLegacyAssets? legacyAssets,
    PlatformCapabilities? capabilities,
    List<IrodoriModelVariant>? variants,
  }) async {
    final l10n = await openTtsTab(
      tester,
      httpClient: httpClient,
      expectedFileSizes: expectedFileSizes,
      legacyAssets: legacyAssets,
      capabilities: capabilities,
      variants: variants,
    );
    await tester.tap(find.text('Irodori-TTS'));
    await tester.pumpAndSettle();
    return l10n;
  }

  group('Engine selector', () {
    testWidgets('shows three segments: Qwen3-TTS, Piper, Irodori-TTS', (
      tester,
    ) async {
      await openTtsTab(tester);

      expect(find.byType(SegmentedButton<TtsEngineType>), findsOneWidget);
      expect(find.text('Qwen3-TTS'), findsOneWidget);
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
      'hides qwen3/piper settings',
      (tester) async {
        final l10n = await selectIrodoriEngine(tester);

        // Irodori-specific controls are visible.
        expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
        expect(
          find.textContaining(l10n.settings_irodoriSpeakerGuidanceScale),
          findsOneWidget,
        );
        expect(
          find.textContaining(l10n.settings_irodoriCaptionGuidanceScale),
          findsOneWidget,
        );
        expect(
          find.textContaining(l10n.settings_irodoriNumInferenceSteps),
          findsOneWidget,
        );
        // Shared voice reference selector is shown (same as qwen3).
        expect(find.text(l10n.settings_referenceAudioLabel), findsOneWidget);

        // qwen3-specific settings are hidden.
        expect(find.text(l10n.settings_ttsLanguageLabel), findsNothing);
        expect(find.text(l10n.settings_voiceModelTitle), findsNothing);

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

    testWidgets('selecting qwen3 hides Irodori settings', (tester) async {
      final l10n = await selectIrodoriEngine(tester);
      await tester.tap(find.text('Qwen3-TTS'));
      await tester.pumpAndSettle();

      expect(
        find.textContaining(l10n.settings_irodoriSpeakerGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriCaptionGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriNumInferenceSteps),
        findsNothing,
      );
    });
  });

  group('Model download section', () {
    testWidgets('shows download button in idle state', (tester) async {
      final l10n = await selectIrodoriEngine(tester);

      expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
    });

    testWidgets('iOS offers to download the v4.1 MF model', (tester) async {
      final l10n = await selectIrodoriEngine(
        tester,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: true,
          isMacOS: false,
        ),
      );

      expect(find.text(l10n.settings_modelDataDownload), findsOneWidget);
      expect(find.text(IrodoriModelVariant.v41Mf.label), findsOneWidget);
    });

    testWidgets('iOS reports the v4.1 MF model once it is present', (
      tester,
    ) async {
      const variant = IrodoriModelVariant.v41Mf;
      final variantDir = Directory(
        p.join(tempDir.path, 'models', variant.modelDirName),
      )..createSync(recursive: true);
      File(
        p.join(variantDir.path, variant.ggufFileName),
      ).writeAsBytesSync(List.filled(5, 0));

      final l10n = await selectIrodoriEngine(
        tester,
        expectedFileSizes: {for (final v in IrodoriModelVariant.values) v: 5},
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
      // A variant is one GGUF with no sibling directories.
      const variant = IrodoriModelVariant.v3;
      final modelsDir = p.join(tempDir.path, 'models');
      final variantDir = Directory(p.join(modelsDir, variant.modelDirName))
        ..createSync(recursive: true);
      File(
        p.join(variantDir.path, variant.ggufFileName),
      ).writeAsBytesSync(List.filled(5, 0));

      final l10n = await selectIrodoriEngine(
        tester,
        expectedFileSizes: {for (final v in IrodoriModelVariant.values) v: 5},
      );

      expect(
        find.textContaining(l10n.settings_irodoriDownloaded),
        findsOneWidget,
      );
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
        expectedFileSizes: {for (final v in IrodoriModelVariant.values) v: 3},
      );

      await tester.runAsync(() async {
        await tester.tap(find.text(l10n.settings_modelDataDownload));
        // Give the (fast, in-memory) download time to reach a terminal
        // state before pumping settle.
        await Future.delayed(const Duration(milliseconds: 300));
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
          // Give the download time to reach the Downloading state and start
          // awaiting the (empty, still-open) response stream.
          await Future.delayed(const Duration(milliseconds: 300));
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
          await Future.delayed(const Duration(milliseconds: 300));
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
        await Future.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();

      expect(find.text(l10n.settings_retryButton), findsOneWidget);
    });
  });

  group('Synthesis parameter sliders', () {
    testWidgets('shows three sliders with default values', (tester) async {
      await selectIrodoriEngine(tester);

      expect(find.byType(Slider), findsNWidgets(3));
      // Defaults per design D9 / tts_settings_providers.
      expect(find.textContaining('5.0'), findsOneWidget);
      expect(find.textContaining('3.0'), findsOneWidget);
      expect(find.textContaining('40'), findsOneWidget);
    });

    testWidgets(
      'changing speaker_guidance_scale slider persists via provider',
      (tester) async {
        await selectIrodoriEngine(tester);

        final slider = find.byType(Slider).first;
        await tester.ensureVisible(slider);
        await tester.pumpAndSettle();
        await tester.drag(slider, const Offset(80, 0));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SettingsDialog)),
        );
        expect(container.read(irodoriSpeakerGuidanceScaleProvider), isNot(5.0));
      },
    );

    testWidgets('changing num_inference_steps slider persists via provider', (
      tester,
    ) async {
      await selectIrodoriEngine(tester);

      final slider = find.byType(Slider).at(2);
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      await tester.drag(slider, const Offset(-80, 0));
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsDialog)),
      );
      expect(container.read(irodoriNumInferenceStepsProvider), isNot(40));
    });
  });

  group('IrodoriSettingsSection - the variants on iOS', () {
    const iOS = PlatformCapabilities.forPlatform(isIOS: true, isMacOS: false);

    testWidgets('offers v4.1 MF, v5 and v5 PDD 4step, defaulting to v4.1 MF', (
      tester,
    ) async {
      await selectIrodoriEngine(tester, capabilities: iOS);

      final dropdown = tester.widget<DropdownButton<IrodoriModelVariant>>(
        find.byKey(const Key('irodori_variant_dropdown')),
      );
      expect(dropdown.value, IrodoriModelVariant.v41Mf);
      expect(dropdown.items!.map((i) => i.value).toList(), [
        IrodoriModelVariant.v41Mf,
        IrodoriModelVariant.v5,
        IrodoriModelVariant.v5Pdd4,
      ]);
    });

    testWidgets('v5 PDD 4step says nothing about speed', (tester) async {
      await prefs.setString('irodori_model_variant', 'v5-pdd4');
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(find.text(l10n.settings_irodoriVariantSlowOnDevice), findsNothing);
    });

    testWidgets('v5 shows the guidance and step controls with stored values', (
      tester,
    ) async {
      await prefs.setString('irodori_model_variant', 'v5');
      await prefs.setDouble('irodori_speaker_guidance_scale', 4.5);
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(
        find.textContaining(l10n.settings_irodoriSpeakerGuidanceScale),
        findsOneWidget,
      );
      expect(
        find.textContaining(l10n.settings_irodoriCaptionGuidanceScale),
        findsOneWidget,
      );
      expect(
        find.textContaining(l10n.settings_irodoriNumInferenceSteps),
        findsOneWidget,
      );
      expect(find.textContaining('4.5'), findsOneWidget);
      expect(find.text(l10n.settings_irodoriVariantNoGuidance), findsNothing);
    });

    // v5 measured an RTF of 2.48 on an iPad mini (A17 Pro), so the reader is
    // told it is slow and that fewer steps speed it up (design D8).
    testWidgets('v5 says it is slow on this device', (tester) async {
      await prefs.setString('irodori_model_variant', 'v5');
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(
        find.text(l10n.settings_irodoriVariantSlowOnDevice),
        findsOneWidget,
      );
    });

    testWidgets('v4.1 MF says nothing about speed', (tester) async {
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(find.text(l10n.settings_irodoriVariantSlowOnDevice), findsNothing);
    });

    testWidgets('a lineup of one names the variant instead of a choice', (
      tester,
    ) async {
      await selectIrodoriEngine(
        tester,
        capabilities: iOS,
        variants: const [IrodoriModelVariant.v41Mf],
      );

      expect(find.byKey(const Key('irodori_variant_dropdown')), findsNothing);
      expect(find.text(IrodoriModelVariant.v41Mf.label), findsOneWidget);
    });

    testWidgets('shows no guidance or step controls', (tester) async {
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(find.byType(Slider), findsNothing);
      expect(
        find.textContaining(l10n.settings_irodoriSpeakerGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriCaptionGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriNumInferenceSteps),
        findsNothing,
      );
      expect(find.text(l10n.settings_irodoriVariantNoGuidance), findsOneWidget);
    });

    testWidgets('does not say captions are unsupported', (tester) async {
      final l10n = await selectIrodoriEngine(tester, capabilities: iOS);

      expect(find.text(l10n.settings_irodoriVariantNoCaption), findsNothing);
    });

    testWidgets('keeps the stored guidance values', (tester) async {
      await prefs.setDouble('irodori_speaker_guidance_scale', 4.5);
      await selectIrodoriEngine(tester, capabilities: iOS);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsDialog)),
      );
      expect(container.read(irodoriSpeakerGuidanceScaleProvider), 4.5);
    });
  });

  group('IrodoriSettingsSection - model variant', () {
    testWidgets('v5 on the desktop says nothing about speed', (tester) async {
      await prefs.setString('irodori_model_variant', 'v5');
      final l10n = await selectIrodoriEngine(
        tester,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: false,
          isMacOS: true,
        ),
      );

      expect(find.text(l10n.settings_irodoriVariantSlowOnDevice), findsNothing);
    });

    testWidgets('defaults to v3 and offers the desktop variants', (
      tester,
    ) async {
      await selectIrodoriEngine(
        tester,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: false,
          isMacOS: true,
        ),
      );

      final dropdown = tester.widget<DropdownButton<IrodoriModelVariant>>(
        find.byKey(const Key('irodori_variant_dropdown')),
      );
      expect(dropdown.value, IrodoriModelVariant.v3);
      expect(dropdown.items!.map((i) => i.value).toList(), [
        IrodoriModelVariant.v3,
        IrodoriModelVariant.v4,
        IrodoriModelVariant.v5,
        IrodoriModelVariant.v5Pdd4,
      ]);
    });

    testWidgets('v5 PDD 4step shows no guidance or step controls', (
      tester,
    ) async {
      await prefs.setString('irodori_model_variant', 'v5-pdd4');
      await prefs.setDouble('irodori_speaker_guidance_scale', 4.5);
      final l10n = await selectIrodoriEngine(
        tester,
        capabilities: const PlatformCapabilities.forPlatform(
          isIOS: false,
          isMacOS: true,
        ),
      );

      expect(find.byType(Slider), findsNothing);
      expect(
        find.textContaining(l10n.settings_irodoriSpeakerGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriCaptionGuidanceScale),
        findsNothing,
      );
      expect(
        find.textContaining(l10n.settings_irodoriNumInferenceSteps),
        findsNothing,
      );
      expect(find.text(l10n.settings_irodoriVariantNoGuidance), findsOneWidget);
      expect(find.text(l10n.settings_irodoriVariantNoCaption), findsNothing);
      expect(find.text(IrodoriModelVariant.v5Pdd4.label), findsWidgets);

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsDialog)),
      );
      expect(container.read(irodoriSpeakerGuidanceScaleProvider), 4.5);
    });

    testWidgets('v3 shows no caption warning and keeps the slider enabled', (
      tester,
    ) async {
      final l10n = await selectIrodoriEngine(tester);

      expect(find.text(l10n.settings_irodoriVariantNoCaption), findsNothing);

      final slider = tester.widget<Slider>(
        find.byKey(const Key('irodori_caption_guidance_slider')),
      );
      expect(slider.onChanged, isNotNull);
    });

    testWidgets('selecting v4 keeps the caption controls usable', (
      tester,
    ) async {
      final l10n = await selectIrodoriEngine(tester);

      await tester.tap(find.byKey(const Key('irodori_variant_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(IrodoriModelVariant.v4.label).last);
      await tester.pumpAndSettle();

      // v4 took no captions until the engine gained duration correction. The
      // notice is driven by the variant's supportsCaption flag, so it stays in
      // place for a future caption-less variant without being shown here.
      expect(find.text(l10n.settings_irodoriVariantNoCaption), findsNothing);

      final slider = tester.widget<Slider>(
        find.byKey(const Key('irodori_caption_guidance_slider')),
      );
      expect(slider.onChanged, isNotNull);
    });

    testWidgets('the caption guidance value survives a v4 round trip', (
      tester,
    ) async {
      await selectIrodoriEngine(tester);

      final slider = find.byKey(const Key('irodori_caption_guidance_slider'));
      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();
      // Move the slider off its default so a reset would be visible.
      await tester.drag(slider, const Offset(-80, 0));
      await tester.pumpAndSettle();
      final moved = tester.widget<Slider>(slider).value;
      expect(moved, isNot(3.0));

      for (final v in [IrodoriModelVariant.v4, IrodoriModelVariant.v3]) {
        // Dragging the slider scrolled the section; without this the tap
        // lands off-screen and silently hits nothing.
        await tester.ensureVisible(
          find.byKey(const Key('irodori_variant_dropdown')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('irodori_variant_dropdown')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(v.label).last);
        await tester.pumpAndSettle();
      }

      await tester.ensureVisible(slider);
      await tester.pumpAndSettle();

      // Only the control is disabled on v4; the stored value is untouched.
      expect(tester.widget<Slider>(slider).value, moved);
    });

    testWidgets('the variant cannot be switched while a download runs', (
      tester,
    ) async {
      final release = StreamController<List<int>>();
      addTearDown(() {
        if (!release.isClosed) release.close();
      });
      final mockClient = MockClient.streaming((request, _) async {
        return http.StreamedResponse(release.stream, 200, contentLength: 10);
      });

      final l10n = await selectIrodoriEngine(tester, httpClient: mockClient);

      final start = find.text(l10n.settings_modelDataDownload);
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      await tester.tap(start);
      await tester.pump();

      final dropdown = tester.widget<DropdownButton<IrodoriModelVariant>>(
        find.byKey(const Key('irodori_variant_dropdown')),
      );
      expect(
        dropdown.onChanged,
        isNull,
        reason: 'switching mid-transfer would strand a multi-GB download',
      );
    });

    testWidgets('switching back to v3 re-enables the caption slider', (
      tester,
    ) async {
      await selectIrodoriEngine(tester);

      await tester.tap(find.byKey(const Key('irodori_variant_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(IrodoriModelVariant.v4.label).last);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('irodori_variant_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(IrodoriModelVariant.v3.label).last);
      await tester.pumpAndSettle();

      final slider = tester.widget<Slider>(
        find.byKey(const Key('irodori_caption_guidance_slider')),
      );
      expect(slider.onChanged, isNotNull);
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
