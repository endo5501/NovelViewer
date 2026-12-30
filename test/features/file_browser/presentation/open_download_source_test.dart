import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/presentation/file_browser_panel.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';

import '../../../helpers/localized_material_app.dart';

const _title = '異世界転生物語';
const _label = 'ダウンロード元を開く';
const _failure = 'ダウンロード元を開けませんでした';
const _url = 'https://novel18.syosetu.com/n1234ab/';
const _host = 'novel18.syosetu.com';
const _folder = 'narou_n1234ab';
const _episode = FileEntry(
  name: '0001.txt',
  path: '/library/$_folder/0001.txt',
);

void main() {
  late List<String> opened;
  late Future<bool> Function() browserAnswer;

  setUp(() {
    opened = [];
    browserAnswer = () async => true;
  });

  Future<ProviderContainer> pumpPanel(
    WidgetTester tester, {
    String currentDirectory = '/library',
    String siteType = 'narou',
    String url = _url,
    bool registered = true,
    ValueNotifier<bool>? panelShown,
  }) async {
    final shown = panelShown ?? ValueNotifier(true);
    if (panelShown == null) addTearDown(shown.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          libraryPathProvider.overrideWithValue('/library'),
          allNovelsProvider.overrideWith(
            (ref) async => [
              // Another novel first, so the entry has to pick by folder.
              NovelMetadata(
                siteType: 'kakuyomu',
                novelId: '1',
                title: '別の小説',
                url: 'https://kakuyomu.jp/works/1',
                folderName: 'kakuyomu_1',
                episodeCount: 1,
                downloadedAt: DateTime(2024, 1, 1),
              ),
              if (registered)
                NovelMetadata(
                  siteType: siteType,
                  novelId: 'n1234ab',
                  title: _title,
                  url: url,
                  folderName: _folder,
                  episodeCount: 1,
                  downloadedAt: DateTime(2024, 1, 1),
                ),
            ],
          ),
          currentDirectoryProvider.overrideWith(
            () => CurrentDirectoryNotifier(currentDirectory),
          ),
          directoryContentsProvider.overrideWith(
            (ref) async => ref.watch(currentDirectoryProvider) == '/library'
                ? const DirectoryContents(
                    files: [],
                    subdirectories: [
                      DirectoryEntry(
                        name: _folder,
                        path: '/library/$_folder',
                        displayName: _title,
                      ),
                    ],
                  )
                : const DirectoryContents(
                    files: [_episode],
                    subdirectories: [],
                  ),
          ),
          openInBrowserProvider.overrideWithValue((uri) {
            opened.add(uri.toString());
            return browserAnswer();
          }),
        ],
        child: LocalizedMaterialApp(
          home: Scaffold(
            // Where the app hosts the panel. A drawer covers what the page
            // shows at its bottom, so a message has to be seen past it.
            drawer: Drawer(
              child: ValueListenableBuilder(
                valueListenable: shown,
                builder: (_, isShown, _) =>
                    isShown ? const FileBrowserPanel() : const SizedBox(),
              ),
            ),
          ),
        ),
      ),
    );
    tester.state<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(
      tester.element(find.byType(FileBrowserPanel)),
    );
  }

  Future<void> longPressTile(WidgetTester tester) async {
    await tester.longPress(find.text(_title));
    await tester.pumpAndSettle();
  }

  Future<void> rightClickTile(WidgetTester tester) async {
    await tester.tap(find.text(_title), buttons: kSecondaryButton);
    await tester.pumpAndSettle();
  }

  Future<void> pressToolbarButton(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('file_browser_novel_menu_button')));
    await tester.pumpAndSettle();
  }

  Future<void> chooseEntry(WidgetTester tester) async {
    await tester.tap(find.text(_label));
    await tester.pumpAndSettle();
  }

  for (final (name, directory, openMenu) in [
    ('長押し', '/library', longPressTile),
    ('右クリック', '/library', rightClickTile),
    ('「…」', '/library/$_folder', pressToolbarButton),
  ]) {
    testWidgets('$nameのメニューで「更新」の直後に出て、ホスト名を示し、保存されている URL を開く', (
      tester,
    ) async {
      await pumpPanel(tester, currentDirectory: directory);
      await openMenu(tester);

      final entries = find.byType(PopupMenuItem<String>);
      Finder inEntry(int index, String text) =>
          find.descendant(of: entries.at(index), matching: find.text(text));
      expect(inEntry(0, '更新'), findsOneWidget);
      expect(inEntry(1, _label), findsOneWidget);
      expect(inEntry(1, _host), findsOneWidget);
      expect(inEntry(2, 'タイトル変更'), findsOneWidget);

      await chooseEntry(tester);
      expect(opened, [_url]);
      expect(find.text(_failure), findsNothing);
    });
  }

  group('項目が出ない', () {
    testWidgets('Web のコレクション', (tester) async {
      await pumpPanel(tester, siteType: 'web');
      await longPressTile(tester);

      expect(find.text('更新'), findsOneWidget);
      expect(find.text(_label), findsNothing);
    });

    testWidgets('開けない URL の小説', (tester) async {
      await pumpPanel(tester, url: 'file://host/etc/passwd');
      await longPressTile(tester);

      expect(find.text('更新'), findsOneWidget);
      expect(find.text(_label), findsNothing);
    });

    testWidgets('整理フォルダ', (tester) async {
      await pumpPanel(tester, registered: false);
      await longPressTile(tester);

      expect(find.text('フォルダ名変更'), findsOneWidget);
      expect(find.text(_label), findsNothing);
    });
  });

  for (final (outcome, answer) in <(String, Future<bool> Function())>[
    ('開けた', () async => true),
    ('開けなかった', () async => false),
    ('例外になった', () async => throw Exception('no browser')),
  ]) {
    testWidgets('ブラウザが$outcome場合も、現在地と開いている話は変わらない', (tester) async {
      browserAnswer = answer;
      final container = await pumpPanel(
        tester,
        currentDirectory: '/library/$_folder',
      );
      container.read(selectedFileProvider.notifier).selectFile(_episode);
      await tester.pumpAndSettle();

      await pressToolbarButton(tester);
      await chooseEntry(tester);

      expect(opened, [_url]);
      expect(container.read(currentDirectoryProvider), '/library/$_folder');
      expect(container.read(selectedFileProvider)?.path, _episode.path);
      expect(
        find.text(_failure).hitTestable(),
        outcome == '開けた' ? findsNothing : findsOneWidget,
      );
      if (outcome == '開けた') return;

      await tester.tap(find.text('閉じる'));
      await tester.pumpAndSettle();
      expect(find.text(_failure), findsNothing);
      expect(find.byType(FileBrowserPanel), findsOneWidget);
    });
  }

  testWidgets('待つ間にパネルが無くなっても、失敗を知らせる', (tester) async {
    final answer = Completer<bool>();
    browserAnswer = () => answer.future;
    final shown = ValueNotifier(true);
    addTearDown(shown.dispose);
    await pumpPanel(tester, panelShown: shown);
    await longPressTile(tester);
    await chooseEntry(tester);

    shown.value = false;
    await tester.pumpAndSettle();
    answer.complete(false);
    await tester.pumpAndSettle();

    expect(find.text(_failure).hitTestable(), findsOneWidget);
  });
}
