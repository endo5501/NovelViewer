import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/app.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/reading_progress/providers/reading_progress_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';
import 'package:novel_viewer/shared/providers/layout_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _episode = FileEntry(
  name: '1_第1話.txt',
  path: '/library/kakuyomu_1/1_第1話.txt',
);

void main() {
  late SharedPreferences prefs;
  late List<String> opened;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    opened = [];
  });

  final sourceButton = find.byKey(const Key('episode_source_button'));
  final collectionButton = find.byKey(const Key('new_collection_button'));
  final moreButton = find.byKey(const Key('appbar_more_button'));

  Future<void> pumpHome(
    WidgetTester tester, {
    required bool narrow,
    bool withEpisode = true,
    String siteType = 'kakuyomu',
  }) async {
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        libraryPathProvider.overrideWithValue('/library'),
        // The test surface is 800 wide.
        shellBreakpointProvider.overrideWithValue(narrow ? 900 : 800),
        readingProgressStartupProvider.overrideWith(
          (ref) => Completer<void>().future,
        ),
        allNovelsProvider.overrideWith(
          (ref) => [
            NovelMetadata(
              siteType: siteType,
              novelId: '1',
              title: '作品',
              url: 'https://kakuyomu.jp/works/1',
              folderName: 'kakuyomu_1',
              episodeCount: 2,
              downloadedAt: DateTime(2026),
            ),
          ],
        ),
        fileContentProvider.overrideWith((ref) async => '本文。'),
        resolveEpisodeSourceProvider.overrideWithValue(
          () async => Uri.parse('https://kakuyomu.jp/works/1/episodes/1'),
        ),
        openInBrowserProvider.overrideWithValue((uri) async {
          opened.add('$uri');
          return true;
        }),
      ],
    );
    addTearDown(container.dispose);
    if (withEpisode) {
      container.read(selectedFileProvider.notifier).selectFile(_episode);
    }
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const NovelViewerApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openMore(WidgetTester tester) async {
    await tester.tap(moreButton);
    await tester.pumpAndSettle();
  }

  group('wide layout', () {
    testWidgets('has both actions as buttons and no menu', (tester) async {
      await pumpHome(tester, narrow: false);
      expect(sourceButton, findsOneWidget);
      expect(collectionButton, findsOneWidget);
      expect(moreButton, findsNothing);
    });

    testWidgets('the button names the site and opens the page', (tester) async {
      await pumpHome(tester, narrow: false);
      expect(
        tester.widget<IconButton>(sourceButton).tooltip,
        contains('kakuyomu.jp'),
      );
      await tester.tap(sourceButton);
      await tester.pumpAndSettle();
      expect(opened, ['https://kakuyomu.jp/works/1/episodes/1']);
    });

    testWidgets('the button is disabled with no episode open', (tester) async {
      await pumpHome(tester, narrow: false, withEpisode: false);
      expect(tester.widget<IconButton>(sourceButton).onPressed, isNull);
    });

    testWidgets('the button is disabled for another site', (tester) async {
      await pumpHome(tester, narrow: false, siteType: 'aozora');
      expect(tester.widget<IconButton>(sourceButton).onPressed, isNull);
    });
  });

  group('narrow layout', () {
    testWidgets('gathers both actions in the menu at the end', (tester) async {
      await pumpHome(tester, narrow: true);
      expect(sourceButton, findsNothing);
      expect(collectionButton, findsNothing);
      expect(
        tester.getCenter(moreButton).dx,
        greaterThan(tester.getCenter(find.byIcon(Icons.settings)).dx),
      );

      await openMore(tester);
      expect(sourceButton, findsOneWidget);
      expect(collectionButton, findsOneWidget);
    });

    testWidgets('the entry names the site and opens the page', (tester) async {
      await pumpHome(tester, narrow: true);
      await openMore(tester);
      expect(
        find.descendant(of: sourceButton, matching: find.text('kakuyomu.jp')),
        findsOneWidget,
      );
      await tester.tap(sourceButton);
      await tester.pumpAndSettle();
      expect(opened, ['https://kakuyomu.jp/works/1/episodes/1']);
    });

    testWidgets('the entry creates a collection', (tester) async {
      await pumpHome(tester, narrow: true);
      await openMore(tester);
      await tester.tap(collectionButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('create_collection_name_field')),
        findsOneWidget,
      );
    });

    testWidgets('the entry is disabled with no episode open', (tester) async {
      await pumpHome(tester, narrow: true, withEpisode: false);
      await openMore(tester);
      await tester.tap(sourceButton);
      await tester.pumpAndSettle();
      expect(opened, isEmpty);
      // A disabled entry leaves the menu open.
      expect(sourceButton, findsOneWidget);
    });
  });
}
