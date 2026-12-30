import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/presentation/file_browser_panel.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/llm_summary/providers/llm_summary_providers.dart';
import 'package:novel_viewer/features/novel_delete/data/novel_delete_service.dart';
import 'package:novel_viewer/features/novel_delete/providers/novel_delete_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/novel_reference/presentation/reference_sources_dialog.dart';
import 'package:novel_viewer/features/novel_reference/providers/novel_reference_providers.dart';
import 'package:novel_viewer/features/novel_refresh/presentation/refresh_progress_dialog.dart';
import 'package:novel_viewer/features/text_download/providers/text_download_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/bulk_generator.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';
import 'package:novel_viewer/features/tts_bulk_generation/presentation/bulk_generation_screen.dart';
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';
import 'package:path/path.dart' as p;

import '../../../helpers/localized_material_app.dart';

const _title = '異世界転生物語';
const _episode = '0001.txt';

/// [path] with forward slashes, so that one expectation holds on Windows too:
/// the app joins paths with the platform's separator.
String _slashed(String path) => path.replaceAll(r'\', '/');

NovelMetadata _novel(String folderName) => NovelMetadata(
  siteType: folderName.split('_').first,
  novelId: folderName.split('_').last,
  title: _title,
  url: 'https://example.com/$folderName',
  folderName: folderName,
  episodeCount: 3,
  downloadedAt: DateTime(2024, 1, 1),
);

/// Moves nothing on disk; answers where the folder would have gone.
class _FakeFileSystemService extends FileSystemService {
  final moved = <({String from, String to})>[];
  bool failMove = false;

  /// Holds the move until completed, when set.
  Completer<void>? moveGate;

  @override
  Future<String> moveDirectory(String srcPath, String destParentPath) async {
    await moveGate?.future;
    if (failMove) {
      throw DirectoryOpException(DirectoryOpError.nameCollision, 'forced');
    }
    moved.add((from: _slashed(srcPath), to: _slashed(destParentPath)));
    return p.join(destParentPath, p.basename(srcPath));
  }

  @override
  Future<List<String>> listOrganizationalFolderTree(
    String libraryPath,
    Set<String> novelFolderNames,
  ) async => ['/library/完結済み'];
}

class _RecordingDownloadNotifier extends DownloadNotifier {
  final refreshed = <({String name, String parent})>[];

  @override
  DownloadState build() => const DownloadState();

  @override
  Future<void> refreshNovel(
    String folderName, {
    required String parentPath,
  }) async => refreshed.add((name: folderName, parent: _slashed(parentPath)));
}

class _EmptyBulkGenerator extends Fake implements BulkGenerator {
  @override
  BulkStartBlock? get startBlock => null;

  @override
  Future<List<BulkEpisode>> loadEpisodes() async => [];

  @override
  Future<String?> currentEpisode() async => null;
}

class _EmptyDriveTransfers extends Fake implements TtsDriveNovelTransfers {
  @override
  Future<Map<int, EpisodeTransferRow>> loadStatuses() async => {};
}

class _RecordingNovelDeleteService extends Fake implements NovelDeleteService {
  final deleted = <({String name, String path})>[];
  bool fail = false;

  @override
  Future<void> delete(String folderName, String folderPath) async {
    if (fail) throw const FileSystemException('in use');
    deleted.add((name: folderName, path: _slashed(folderPath)));
  }
}

void main() {
  late _FakeFileSystemService fs;
  late _RecordingNovelDeleteService deleteService;
  late _RecordingDownloadNotifier downloads;
  late List<String> bulkOpened;
  late List<String> driveOpened;

  setUp(() {
    fs = _FakeFileSystemService();
    deleteService = _RecordingNovelDeleteService();
    downloads = _RecordingDownloadNotifier();
    bulkOpened = [];
    driveOpened = [];
  });

  Future<ProviderContainer> pumpPanel(
    WidgetTester tester, {
    required String currentDirectory,
    String libraryPath = '/library',
    String folderName = 'narou_n1234ab',
    Future<List<NovelMetadata>>? novels,
    bool llm = true,
    bool tts = true,
    TtsDriveAccess drive = TtsDriveAccess.signedIn,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        // A fresh scope per call, so one test can compare two locations.
        key: UniqueKey(),
        overrides: [
          libraryPathProvider.overrideWithValue(libraryPath),
          allNovelsProvider.overrideWith(
            (ref) => novels ?? [_novel(folderName)],
          ),
          currentDirectoryProvider.overrideWith(
            () => CurrentDirectoryNotifier(currentDirectory),
          ),
          directoryContentsProvider.overrideWith((ref) async {
            final dir = ref.watch(currentDirectoryProvider)!;
            return DirectoryContents(
              files: [FileEntry(name: _episode, path: '$dir/$_episode')],
              subdirectories: [
                if (dir == '/library')
                  DirectoryEntry(
                    name: folderName,
                    path: '/library/$folderName',
                    displayName: _title,
                  ),
              ],
            );
          }),
          fileSystemServiceProvider.overrideWithValue(fs),
          novelDeleteServiceProvider.overrideWith((ref) async => deleteService),
          novelReferenceRelationsProvider.overrideWith((ref) async => const []),
          llmSummarySupportedProvider.overrideWithValue(llm),
          ttsSupportedProvider.overrideWithValue(tts),
          ttsDriveAccessProvider.overrideWithValue(drive),
          downloadProvider.overrideWith(() => downloads),
          bulkGeneratorFactoryProvider.overrideWithValue(({
            required folderPath,
          }) {
            bulkOpened.add(_slashed(folderPath));
            return _EmptyBulkGenerator();
          }),
          ttsDriveServiceFactoryProvider.overrideWithValue(({
            required folderPath,
            required title,
          }) async {
            driveOpened.add(_slashed(folderPath));
            return _EmptyDriveTransfers();
          }),
        ],
        child: const LocalizedMaterialApp(
          home: Scaffold(body: FileBrowserPanel()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    return ProviderScope.containerOf(
      tester.element(find.byType(FileBrowserPanel)),
    );
  }

  Finder menuButton() =>
      find.byKey(const Key('file_browser_novel_menu_button'));

  bool isEnabled(WidgetTester tester) =>
      tester.widget<IconButton>(menuButton()).onPressed != null;

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(menuButton());
    await tester.pumpAndSettle();
  }

  Future<void> choose(WidgetTester tester, String item) async {
    await tester.tap(find.widgetWithText(PopupMenuItem<String>, item));
    await tester.pumpAndSettle();
  }

  List<String> menuEntries(WidgetTester tester) => [
    for (final item in tester.widgetList<PopupMenuItem<String>>(
      find.byType(PopupMenuItem<String>),
    ))
      // An entry may carry a second line below its label.
      tester
          .widget<Text>(
            find
                .descendant(
                  of: find.byWidget(item),
                  matching: find.byType(Text),
                )
                .first,
          )
          .data!,
  ];

  void openEpisode(ProviderContainer container, String folder) => container
      .read(selectedFileProvider.notifier)
      .selectFile(FileEntry(name: _episode, path: '$folder/$_episode'));

  group('有効・無効', () {
    testWidgets('小説フォルダでは、話を開いていなくても有効である', (tester) async {
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );

      expect(container.read(selectedFileProvider), isNull);
      expect(isEnabled(tester), isTrue);
    });

    testWidgets('小説フォルダ内のサブフォルダでも有効である', (tester) async {
      await pumpPanel(tester, currentDirectory: '/library/narou_n1234ab/第二部');

      expect(isEnabled(tester), isTrue);
    });

    testWidgets('ライブラリルートでは表示されたまま無効である', (tester) async {
      await pumpPanel(tester, currentDirectory: '/library');

      expect(isEnabled(tester), isFalse);
    });

    testWidgets('整理フォルダでは表示されたまま無効である', (tester) async {
      await pumpPanel(tester, currentDirectory: '/library/完結済み');

      expect(isEnabled(tester), isFalse);
    });

    testWidgets('小説一覧の読み込み中は無効で、読み込み後に有効になる', (tester) async {
      final novels = Completer<List<NovelMetadata>>();
      await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
        novels: novels.future,
      );
      expect(isEnabled(tester), isFalse);

      novels.complete([_novel('narou_n1234ab')]);
      await tester.pumpAndSettle();

      expect(isEnabled(tester), isTrue);
    });
  });

  group('メニューの項目', () {
    const all = [
      '更新',
      'ダウンロード元を開く',
      'タイトル変更',
      '参照元の設定...',
      '読み上げ音声の一括生成',
      '読み上げ音声の受け渡し',
      '移動',
      '削除',
    ];

    /// The entries of the tile's long-press menu and of the toolbar's menu.
    Future<(List<String>, List<String>)> bothMenus(
      WidgetTester tester, {
      String folderName = 'narou_n1234ab',
      bool llm = true,
      bool tts = true,
      TtsDriveAccess drive = TtsDriveAccess.signedIn,
    }) async {
      Future<void> pumpAt(String dir) => pumpPanel(
        tester,
        currentDirectory: dir,
        folderName: folderName,
        llm: llm,
        tts: tts,
        drive: drive,
      );
      await pumpAt('/library');
      await tester.longPress(find.text(_title));
      await tester.pumpAndSettle();
      final fromTile = menuEntries(tester);

      await pumpAt('/library/$folderName');
      await openMenu(tester);
      return (fromTile, menuEntries(tester));
    }

    testWidgets('タイルのメニューと項目・並びが同じである', (tester) async {
      final (fromTile, fromToolbar) = await bothMenus(tester);

      expect(fromToolbar, all);
      expect(fromToolbar, fromTile);
    });

    testWidgets('使えない機能の項目は出ない', (tester) async {
      final (fromTile, fromToolbar) = await bothMenus(
        tester,
        llm: false,
        tts: false,
        drive: TtsDriveAccess.hidden,
      );

      expect(fromToolbar, ['更新', 'ダウンロード元を開く', 'タイトル変更', '移動', '削除']);
      expect(fromToolbar, fromTile);
    });

    testWidgets('Web のコレクションではダウンロード元と音声の受け渡しが出ない', (tester) async {
      final (fromTile, fromToolbar) = await bothMenus(
        tester,
        folderName: 'web_my_list',
      );

      expect(
        fromToolbar,
        [...all]
          ..remove('ダウンロード元を開く')
          ..remove('読み上げ音声の受け渡し'),
      );
      expect(fromToolbar, fromTile);
    });

    testWidgets('サブフォルダにいるときは親の小説が対象になる', (tester) async {
      await pumpPanel(tester, currentDirectory: '/library/narou_n1234ab/第二部');

      await openMenu(tester);
      await choose(tester, '削除');
      expect(find.textContaining(_title), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();

      expect(deleteService.deleted, [
        (name: 'narou_n1234ab', path: '/library/narou_n1234ab'),
      ]);
    });
  });

  group('現在地と開いている話', () {
    testWidgets('メニューを選ばずに閉じても変わらない', (tester) async {
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );
      openEpisode(container, '/library/narou_n1234ab');

      await openMenu(tester);
      expect(find.byType(PopupMenuItem<String>), findsWidgets);
      await tester.tapAt(const Offset(5, 590));
      await tester.pumpAndSettle();

      expect(find.byType(PopupMenuItem<String>), findsNothing);
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/narou_n1234ab',
      );
      expect(
        _slashed(container.read(selectedFileProvider)!.path),
        '/library/narou_n1234ab/$_episode',
      );
    });

    testWidgets('参照元の設定から戻っても変わらない', (tester) async {
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );
      openEpisode(container, '/library/narou_n1234ab');

      await openMenu(tester);
      await choose(tester, '参照元の設定...');
      expect(find.byType(ReferenceSourcesDialog), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'キャンセル'));
      await tester.pumpAndSettle();

      expect(find.byType(ReferenceSourcesDialog), findsNothing);
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/narou_n1234ab',
      );
      expect(
        _slashed(container.read(selectedFileProvider)!.path),
        '/library/narou_n1234ab/$_episode',
      );
    });

    for (final (item, view, opened) in [
      ('読み上げ音声の一括生成', BulkGenerationView, () => bulkOpened),
      ('読み上げ音声の受け渡し', TtsDriveTransferView, () => driveOpened),
    ]) {
      testWidgets('$itemの画面をその小説で開き、戻っても変わらない', (tester) async {
        final container = await pumpPanel(
          tester,
          currentDirectory: '/library/narou_n1234ab',
        );
        openEpisode(container, '/library/narou_n1234ab');

        await openMenu(tester);
        await choose(tester, item);
        expect(find.byType(view), findsOneWidget);
        expect(opened(), ['/library/narou_n1234ab']);
        await tester.tap(find.byIcon(Icons.close));
        await tester.pumpAndSettle();

        expect(find.byType(view), findsNothing);
        expect(
          _slashed(container.read(currentDirectoryProvider)!),
          '/library/narou_n1234ab',
        );
        expect(
          _slashed(container.read(selectedFileProvider)!.path),
          '/library/narou_n1234ab/$_episode',
        );
      });
    }

    testWidgets('更新は、整理フォルダの中の元の位置に対して始まる', (tester) async {
      await pumpPanel(tester, currentDirectory: '/library/完結済み/narou_n1234ab');

      await openMenu(tester);
      // The progress dialog animates for as long as the refresh runs.
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, '更新'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      expect(downloads.refreshed, [
        (name: 'narou_n1234ab', parent: '/library/完結済み'),
      ]);
      expect(find.byType(RefreshProgressDialog), findsOneWidget);
    });

    testWidgets('移動すると両方が移動先に追従する', (tester) async {
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );
      openEpisode(container, '/library/narou_n1234ab');

      await openMenu(tester);
      await choose(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();

      expect(fs.moved, [(from: '/library/narou_n1234ab', to: '/library/完結済み')]);
      const movedTo = '/library/完結済み/narou_n1234ab';
      expect(_slashed(container.read(currentDirectoryProvider)!), movedTo);
      expect(
        _slashed(container.read(selectedFileProvider)!.path),
        '$movedTo/$_episode',
      );
    });

    testWidgets('移動中に別のフォルダを開いたら、そのままにする', (tester) async {
      // Reopening only the episode would pair it with another novel's folder.
      final gate = fs.moveGate = Completer<void>();
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );
      openEpisode(container, '/library/narou_n1234ab');

      await openMenu(tester);
      await choose(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();
      container
          .read(currentDirectoryProvider.notifier)
          .setDirectory('/library/読書中');
      gate.complete();
      await tester.pumpAndSettle();

      expect(fs.moved, hasLength(1));
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/読書中',
      );
      expect(container.read(selectedFileProvider), isNull);
    });

    testWidgets('移動が終わるまで、一覧の操作を受け付けない', (tester) async {
      // Entering the novel again would put its old path back in use.
      final gate = fs.moveGate = Completer<void>();
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab',
      );
      openEpisode(container, '/library/narou_n1234ab');

      await openMenu(tester);
      await choose(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_title), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(_slashed(container.read(currentDirectoryProvider)!), '/library');

      gate.complete();
      await tester.pumpAndSettle();
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/完結済み/narou_n1234ab',
      );
      // And accepted again afterwards.
      await tester.tap(find.byIcon(Icons.arrow_upward));
      await tester.pumpAndSettle();
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/完結済み',
      );
    });

    testWidgets('削除に失敗して小説が残っていれば、元の場所で話を開き直す', (tester) async {
      final library = Directory.systemTemp.createTempSync('novel_menu');
      addTearDown(() => library.deleteSync(recursive: true));
      final novel = p.join(library.path, 'narou_n1234ab');
      File(p.join(novel, _episode)).createSync(recursive: true);
      deleteService.fail = true;
      final container = await pumpPanel(
        tester,
        libraryPath: library.path,
        currentDirectory: novel,
      );
      openEpisode(container, novel);

      await openMenu(tester);
      await choose(tester, '削除');
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(container.read(currentDirectoryProvider), novel);
      expect(container.read(selectedFileProvider)?.name, _episode);
    });

    testWidgets('移動に失敗すると元の場所のままで、話も開いている', (tester) async {
      fs.failMove = true;
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/narou_n1234ab/第二部',
      );
      openEpisode(container, '/library/narou_n1234ab/第二部');

      await openMenu(tester);
      await choose(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();

      expect(find.byType(SnackBar), findsOneWidget);
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/narou_n1234ab/第二部',
      );
      expect(
        _slashed(container.read(selectedFileProvider)!.path),
        '/library/narou_n1234ab/第二部/$_episode',
      );
    });

    testWidgets('削除すると親フォルダに戻り、話が閉じる', (tester) async {
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/完結済み/narou_n1234ab',
      );
      openEpisode(container, '/library/完結済み/narou_n1234ab');

      await openMenu(tester);
      await choose(tester, '削除');
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();

      expect(deleteService.deleted, hasLength(1));
      expect(
        _slashed(container.read(currentDirectoryProvider)!),
        '/library/完結済み',
      );
      expect(container.read(selectedFileProvider), isNull);
    });
  });
}
