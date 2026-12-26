import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/presentation/file_browser_panel.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/bulk_generator.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/tts_multi_episode_runner.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';
import 'package:novel_viewer/features/tts_bulk_generation/presentation/bulk_generation_screen.dart';
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';

import '../../../helpers/localized_material_app.dart';

const _menuItem = '読み上げ音声の一括生成';

class _Directory extends CurrentDirectoryNotifier {
  @override
  String? build() => '/library';
}

class _EmptyGenerator implements BulkGenerator {
  @override
  BulkStartBlock? get startBlock => null;

  @override
  Future<List<BulkEpisode>> loadEpisodes() async => [];

  @override
  Future<BulkEpisode?> loadEpisode(String fileName) async => null;

  @override
  Future<String?> currentEpisode() async => null;

  @override
  Future<BulkOutcome> run(
    List<BulkTarget> targets, {
    required void Function(BulkProgress progress) onProgress,
    required void Function(String fileName) onEpisodeDone,
  }) => throw UnimplementedError();

  @override
  void cancel() {}
}

/// Shows a library with one folder and returns the folders whose bulk screen
/// was opened.
Future<List<String>> _pump(
  WidgetTester tester, {
  bool isNovel = true,
  bool ttsSupported = true,
}) async {
  final opened = <String>[];
  const folderName = 'narou_n1234ab';
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        directoryContentsProvider.overrideWith(
          (ref) async => const DirectoryContents(
            files: [],
            subdirectories: [
              DirectoryEntry(
                name: folderName,
                path: '/library/$folderName',
                displayName: 'テスト小説',
              ),
            ],
          ),
        ),
        currentDirectoryProvider.overrideWith(_Directory.new),
        libraryPathProvider.overrideWithValue('/library'),
        ttsSupportedProvider.overrideWithValue(ttsSupported),
        allNovelsProvider.overrideWith(
          (ref) => [
            if (isNovel)
              NovelMetadata(
                siteType: 'narou',
                novelId: folderName,
                title: 'テスト小説',
                url: 'https://example.com/$folderName',
                folderName: folderName,
                episodeCount: 1,
                downloadedAt: DateTime(2024, 1, 1),
              ),
          ],
        ),
        bulkGeneratorFactoryProvider.overrideWithValue(({required folderPath}) {
          opened.add(folderPath);
          return _EmptyGenerator();
        }),
      ],
      child: const LocalizedMaterialApp(
        home: Scaffold(body: FileBrowserPanel()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

Future<void> _rightClick(WidgetTester tester) async {
  final center = tester.getCenter(find.text('テスト小説'));
  final gesture = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: kSecondaryMouseButton,
  );
  await gesture.addPointer(location: center);
  await gesture.down(center);
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the right-click menu of a novel opens its screen', (
    tester,
  ) async {
    final opened = await _pump(tester);

    await _rightClick(tester);
    await tester.tap(find.text(_menuItem));
    await tester.pumpAndSettle();

    expect(find.byType(BulkGenerationView), findsOneWidget);
    expect(opened, ['/library/narou_n1234ab']);
  });

  testWidgets('the long-press menu has the same item', (tester) async {
    await _pump(tester);

    await tester.longPress(find.text('テスト小説'));
    await tester.pumpAndSettle();

    expect(find.text(_menuItem), findsOneWidget);
  });

  testWidgets('a folder that is no novel has no item', (tester) async {
    await _pump(tester, isNovel: false);

    await _rightClick(tester);

    expect(find.text('移動'), findsOneWidget);
    expect(find.text(_menuItem), findsNothing);
  });

  testWidgets('without read-aloud there is no item', (tester) async {
    await _pump(tester, ttsSupported: false);

    await _rightClick(tester);

    expect(find.text('移動'), findsOneWidget);
    expect(find.text(_menuItem), findsNothing);
  });
}
