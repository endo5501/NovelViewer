import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/presentation/file_browser_panel.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';

import '../../../helpers/localized_material_app.dart';

const _menuItem = '読み上げ音声の受け渡し';

class _Directory extends CurrentDirectoryNotifier {
  @override
  String? build() => '/library';
}

class _NoTransfers implements TtsDriveNovelTransfers {
  final opened = <String>[];

  @override
  Future<Map<int, EpisodeTransferRow>> loadStatuses() async => {};

  @override
  Future<List<TransferConfirmation>> confirmationsFor(
    TransferDirection direction,
    List<int> episodes,
  ) async => [];

  @override
  Future<BatchOutcome> runBatch(
    TransferDirection direction,
    List<int> episodes, {
    TransferCancelToken? cancel,
    TransferProgressCallback? onProgress,
  }) async => throw UnimplementedError();

  @override
  Future<void> deleteFromDrive(List<int> episodes) async {}
}

Future<_NoTransfers> _pump(
  WidgetTester tester, {
  required String folderName,
  TtsDriveAccess access = TtsDriveAccess.signedIn,
}) async {
  final transfers = _NoTransfers();
  final dir = DirectoryEntry(
    name: folderName,
    path: '/library/$folderName',
    displayName: 'テスト小説',
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        directoryContentsProvider.overrideWith(
          (ref) async => DirectoryContents(files: [], subdirectories: [dir]),
        ),
        currentDirectoryProvider.overrideWith(_Directory.new),
        libraryPathProvider.overrideWithValue('/library'),
        allNovelsProvider.overrideWith(
          (ref) => [
            NovelMetadata(
              siteType: folderName.startsWith('web_') ? 'web' : 'narou',
              novelId: folderName,
              title: 'テスト小説',
              url: 'https://example.com/$folderName',
              folderName: folderName,
              episodeCount: 1,
              downloadedAt: DateTime(2024, 1, 1),
            ),
          ],
        ),
        ttsDriveAccessProvider.overrideWithValue(access),
        ttsDriveServiceFactoryProvider.overrideWithValue(({
          required folderPath,
          required title,
        }) async {
          transfers.opened.add(folderPath);
          return transfers;
        }),
      ],
      child: const LocalizedMaterialApp(
        home: Scaffold(body: FileBrowserPanel()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return transfers;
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
  testWidgets('signed in: the right-click menu opens the novel\'s screen', (
    tester,
  ) async {
    final transfers = await _pump(tester, folderName: 'narou_n1234ab');

    await _rightClick(tester);
    expect(find.text(_menuItem), findsOneWidget);

    await tester.tap(find.text(_menuItem));
    await tester.pumpAndSettle();

    expect(find.byType(TtsDriveTransferView), findsOneWidget);
    expect(transfers.opened, ['/library/narou_n1234ab']);
  });

  testWidgets('the long-press menu has the same item', (tester) async {
    await _pump(tester, folderName: 'narou_n1234ab');

    await tester.longPress(find.byIcon(Icons.menu_book));
    await tester.pumpAndSettle();

    expect(find.text(_menuItem), findsOneWidget);
  });

  testWidgets('needing to sign in again keeps the item', (tester) async {
    await _pump(
      tester,
      folderName: 'narou_n1234ab',
      access: TtsDriveAccess.needsReauth,
    );

    await _rightClick(tester);

    expect(find.text(_menuItem), findsOneWidget);
  });

  testWidgets('signed out, or a build without sync: no item', (tester) async {
    await _pump(
      tester,
      folderName: 'narou_n1234ab',
      access: TtsDriveAccess.hidden,
    );

    await _rightClick(tester);

    expect(find.text('削除'), findsOneWidget);
    expect(find.text(_menuItem), findsNothing);
  });

  testWidgets('a generic-web collection has no item', (tester) async {
    await _pump(tester, folderName: 'web_my_list');

    await _rightClick(tester);

    expect(find.text('削除'), findsOneWidget);
    expect(find.text(_menuItem), findsNothing);
  });
}
