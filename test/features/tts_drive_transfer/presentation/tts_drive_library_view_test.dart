import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/progress_sync/data/oauth/progress_sync_auth.dart';
import 'package:novel_viewer/features/progress_sync/data/progress_sync_service.dart';
import 'package:novel_viewer/features/progress_sync/presentation/sync_settings_section.dart';
import 'package:novel_viewer/features/progress_sync/providers/progress_sync_settings_providers.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_library.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_library_view.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';

import '../../../helpers/localized_material_app.dart';
import '../fakes.dart';

const _mb = 1024 * 1024;

class _FakeLibrary extends TtsDriveLibrary {
  _FakeLibrary(this.novels) : super(FakeDrive());

  List<TtsDriveNovelSummary> novels;
  final deletedNovels = <String>[];

  @override
  Future<TtsDriveOverview> overview() async => TtsDriveOverview(novels);

  @override
  Future<void> deleteNovel(String novelId) async {
    deletedNovels.add(novelId);
    novels = [
      for (final n in novels)
        if (n.novelId != novelId) n,
    ];
  }
}

class _NoTransfers implements TtsDriveNovelTransfers {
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

class _NoActions implements SyncAccountActions {
  @override
  Future<void> signIn() async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<void> syncNow() async {}
}

TtsDriveNovelSummary _novel(String id, String title, int bytes, int episodes) =>
    TtsDriveNovelSummary(
      novelId: id,
      title: title,
      episodeCount: episodes,
      totalBytes: bytes,
      lastWrittenAt: DateTime.utc(2026, 12, 10),
    );

NovelMetadata _local(String folderName, String title) => NovelMetadata(
  siteType: 'narou',
  novelId: folderName,
  title: title,
  url: 'https://example.com/$folderName',
  folderName: folderName,
  episodeCount: 10,
  downloadedAt: DateTime(2026, 1, 1),
);

late List<String> _opened;

List<Override> _overrides(
  _FakeLibrary library, {
  TtsDriveAccess access = TtsDriveAccess.signedIn,
}) {
  _opened = [];
  return [
    ttsDriveAccessProvider.overrideWithValue(access),
    ttsDriveLibraryProvider.overrideWithValue(library),
    allNovelsProvider.overrideWith((ref) => [_local('narou_a', '手元の小説')]),
    ttsDriveNovelFolderProvider.overrideWithValue(
      (novelId) async => '/library/$novelId',
    ),
    ttsDriveServiceFactoryProvider.overrideWithValue(({
      required folderPath,
      required title,
    }) async {
      _opened.add(folderPath);
      return _NoTransfers();
    }),
  ];
}

Future<void> _pumpView(WidgetTester tester, _FakeLibrary library) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: _overrides(library),
      child: const LocalizedMaterialApp(
        home: Scaffold(body: TtsDriveLibraryView()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  late _FakeLibrary library;

  setUp(() {
    library = _FakeLibrary([
      _novel('narou_a', '手元の小説', 3 * _mb, 12),
      _novel('kakuyomu_b', '消した小説', 512 * 1024, 2),
    ]);
  });

  testWidgets('novels on Drive with episodes and size, and the total', (
    tester,
  ) async {
    await _pumpView(tester, library);

    expect(find.text('手元の小説'), findsOneWidget);
    expect(find.text('12話・3.0 MB'), findsOneWidget);
    expect(find.text('消した小説'), findsOneWidget);
    expect(find.text('2話・512 KB'), findsOneWidget);
    expect(find.text('合計 3.5 MB'), findsOneWidget);
  });

  testWidgets('a novel not on this device is listed and marked, not opened', (
    tester,
  ) async {
    await _pumpView(tester, library);

    expect(find.text('この端末にありません'), findsOneWidget);
    expect(find.widgetWithText(TextButton, '開く'), findsOneWidget);
  });

  testWidgets('a novel here opens its management screen', (tester) async {
    await _pumpView(tester, library);

    await tester.tap(find.widgetWithText(TextButton, '開く'));
    await tester.pumpAndSettle();

    expect(find.byType(TtsDriveTransferView), findsOneWidget);
    expect(_opened, ['/library/narou_a']);
  });

  testWidgets('deleting a novel asks first, then it leaves the list', (
    tester,
  ) async {
    await _pumpView(tester, library);

    await tester.tap(find.byKey(const ValueKey('tts-drive-delete-kakuyomu_b')));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(find.textContaining('消した小説'), findsWidgets);
    expect(library.deletedNovels, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, '削除'));
    await tester.pumpAndSettle();

    expect(library.deletedNovels, ['kakuyomu_b']);
    expect(find.text('消した小説'), findsNothing);
  });

  testWidgets('nothing on Drive says so', (tester) async {
    await _pumpView(tester, _FakeLibrary([]));

    expect(find.text('ドライブに読み上げ音声はありません。'), findsOneWidget);
  });

  group('the sync section', () {
    Future<void> pumpSection(
      WidgetTester tester, {
      required SyncAccountState account,
      required TtsDriveAccess access,
    }) async {
      tester.view.physicalSize = const Size(1000, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ..._overrides(library, access: access),
            syncAccountStateProvider.overrideWithValue(account),
            syncRunStatusProvider.overrideWithValue(const SyncRunStatus()),
            syncAccountActionsProvider.overrideWithValue(_NoActions()),
          ],
          child: const LocalizedMaterialApp(
            home: Scaffold(body: SyncSettingsSection()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('signed in: 音声の管理 opens the Drive overview', (tester) async {
      await pumpSection(
        tester,
        account: const SyncAccountState.signedIn('a@example.com'),
        access: TtsDriveAccess.signedIn,
      );

      await tester.tap(find.text('音声の管理'));
      await tester.pumpAndSettle();

      expect(find.byType(TtsDriveLibraryView), findsOneWidget);
    });

    testWidgets('needing to sign in again keeps it', (tester) async {
      await pumpSection(
        tester,
        account: const SyncAccountState.needsReauth('a@example.com'),
        access: TtsDriveAccess.needsReauth,
      );

      expect(find.text('音声の管理'), findsOneWidget);
    });

    testWidgets('signed out: not shown', (tester) async {
      await pumpSection(
        tester,
        account: const SyncAccountState.signedOut(),
        access: TtsDriveAccess.hidden,
      );

      expect(find.text('音声の管理'), findsNothing);
    });
  });
}
