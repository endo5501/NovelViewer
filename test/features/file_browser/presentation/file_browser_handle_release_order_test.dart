import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/episode_cache/data/episode_cache_database.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/presentation/file_browser_panel.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_delete/data/novel_delete_service.dart';
import 'package:novel_viewer/features/novel_delete/providers/novel_delete_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_dictionary_database.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_database_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/shared/database/folder_db_key.dart';
import 'package:novel_viewer/shared/database/per_folder_db_registry.dart';
import 'package:novel_viewer/shared/database/per_folder_db_registry_provider.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/l10n/app_localization_delegates.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show Database;

/// [path] with forward slashes, so that one expectation holds on Windows too:
/// the app joins paths with the platform's separator.
String _slashed(String path) => path.replaceAll(r'\', '/');

class _TestCurrentDirectoryNotifier extends CurrentDirectoryNotifier {
  final String? _initialValue;
  _TestCurrentDirectoryNotifier(this._initialValue);
  @override
  String? build() => _initialValue;
}

/// Records the per-folder DB `close()` and the file-system operation into one
/// shared [log], so a flow that fails to await the close before the file op is
/// observable as out-of-order. `close()` records after an async gap to surface
/// fire-and-forget release.
class _FakeEpisodeCacheDatabase extends EpisodeCacheDatabase {
  _FakeEpisodeCacheDatabase(this.log) : super('unused');
  final List<String> log;
  @override
  Future<void> close() async {
    await Future<void>.delayed(Duration.zero);
    log.add('close:episode');
  }
}

class _FakeTtsAudioDatabase extends TtsAudioDatabase {
  _FakeTtsAudioDatabase(this.log) : super('unused');
  final List<String> log;
  @override
  Future<void> close() async {
    await Future<void>.delayed(Duration.zero);
    log.add('close:audio');
  }
}

/// Logs every use of the database, and fails it: only when it is touched
/// matters here, not what it holds.
class _OpenLoggingTtsAudioDatabase extends _FakeTtsAudioDatabase {
  _OpenLoggingTtsAudioDatabase(super.log, this.folder);
  final String folder;
  @override
  Future<Database> get database async {
    log.add('open:${_slashed(folder)}');
    throw StateError('not a real database');
  }
}

class _FakeTtsDictionaryDatabase extends TtsDictionaryDatabase {
  _FakeTtsDictionaryDatabase(this.log) : super('unused');
  final List<String> log;
  @override
  Future<void> close() async {
    await Future<void>.delayed(Duration.zero);
    log.add('close:dict');
  }
}

class _RecordingFileSystemService extends FileSystemService {
  _RecordingFileSystemService(this.log);
  final List<String> log;
  List<String> orgFolderTree = const [];

  @override
  Future<String> moveDirectory(String srcPath, String destParentPath) async {
    log.add('fileop:move');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    log.add('fileop:moved');
    return p.join(destParentPath, p.basename(srcPath));
  }

  @override
  Future<DirectoryEntry> renameDirectory(String path_, String newName) async {
    log.add('fileop:rename');
    return DirectoryEntry(
      name: newName,
      path: p.join(p.dirname(path_), newName),
    );
  }

  @override
  Future<void> deleteEmptyDirectory(String path) async {
    log.add('fileop:deleteEmpty');
  }

  @override
  Future<List<String>> listOrganizationalFolderTree(
    String libraryPath,
    Set<String> novelFolderNames,
  ) async => orgFolderTree;
}

class _LoggingNovelDeleteService extends Fake implements NovelDeleteService {
  _LoggingNovelDeleteService(this.log);
  final List<String> log;
  @override
  Future<void> delete(String folderName, String folderPath) async =>
      log.add('fileop:delete');
}

/// A playback that has been stopped but is not over until [finish].
class _EndingPlaybackSession extends Fake implements TtsPlaybackSession {
  final _ended = Completer<void>();
  void finish() => _ended.complete();
  void fail() => _ended.completeError(StateError('shutdown failed'));
  @override
  Future<void> get ended => _ended.future;
}

/// A registry whose handles are the recording fakes, pre-opened for
/// [openFolder] so `closeAll(openFolder)` has something to close (the close is
/// what the order assertion observes).
PerFolderDbRegistry _fakeRegistry(List<String> log, String openFolder) {
  final registry = PerFolderDbRegistry(
    episodeFactory: (_) => _FakeEpisodeCacheDatabase(log),
    audioFactory: (_) => _FakeTtsAudioDatabase(log),
    dictionaryFactory: (_) => _FakeTtsDictionaryDatabase(log),
  );
  registry.episodeCache(openFolder);
  registry.ttsAudio(openFolder);
  registry.ttsDictionary(openFolder);
  return registry;
}

Widget _panel({
  required String currentDir,
  required String libraryPath,
  required FileSystemService fs,
  required List<String> log,
  required PerFolderDbRegistry registry,
  List<NovelMetadata> novels = const [],
  List<DirectoryEntry> subdirectories = const [],
}) {
  return ProviderScope(
    overrides: [
      currentDirectoryProvider.overrideWith(
        () => _TestCurrentDirectoryNotifier(currentDir),
      ),
      libraryPathProvider.overrideWithValue(libraryPath),
      allNovelsProvider.overrideWith((ref) => novels),
      fileSystemServiceProvider.overrideWithValue(fs),
      directoryContentsProvider.overrideWith(
        (ref) async =>
            DirectoryContents(files: const [], subdirectories: subdirectories),
      ),
      // The registry owns the per-folder handles; the move/rename/delete flows
      // release them via `registry.closeAll(folder)` (awaited) before the file
      // operation. Pre-opened with the recording fakes so the close is visible.
      perFolderDbRegistryProvider.overrideWithValue(registry),
    ],
    child: const MaterialApp(
      locale: Locale('ja'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: FileBrowserPanel()),
    ),
  );
}

NovelMetadata _novel(String folderName, String title) => NovelMetadata(
  siteType: 'narou',
  novelId: folderName.split('_').last,
  title: title,
  url: 'https://example.com/$folderName',
  folderName: folderName,
  episodeCount: 1,
  downloadedAt: DateTime(2024, 1, 1),
);

void _expectClosesBeforeFileOp(List<String> log, String fileOp) {
  final opIndex = log.indexOf(fileOp);
  expect(opIndex, greaterThanOrEqualTo(0), reason: '$fileOp SHALL be invoked');
  for (final handle in ['close:episode', 'close:audio', 'close:dict']) {
    final closeIndex = log.indexOf(handle);
    expect(
      closeIndex,
      greaterThanOrEqualTo(0),
      reason: '$handle SHALL be closed during release',
    );
    expect(
      closeIndex,
      lessThan(opIndex),
      reason: '$handle close() MUST complete before $fileOp',
    );
  }
}

void main() {
  testWidgets('move closes all per-folder handles before moveDirectory', (
    tester,
  ) async {
    final log = <String>[];
    final fs = _RecordingFileSystemService(log)
      ..orgFolderTree = ['/library/完結済み'];
    await tester.pumpWidget(
      _panel(
        currentDir: '/library',
        libraryPath: '/library',
        fs: fs,
        log: log,
        registry: _fakeRegistry(log, '/library/narou_n1'),
        novels: [_novel('narou_n1', 'テスト小説')],
        subdirectories: const [
          DirectoryEntry(
            name: 'narou_n1',
            path: '/library/narou_n1',
            displayName: 'テスト小説',
          ),
          DirectoryEntry(name: '完結済み', path: '/library/完結済み'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(
      tester.getCenter(find.text('テスト小説')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('移動'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('完結済み'),
      ),
    );
    await tester.pumpAndSettle();

    _expectClosesBeforeFileOp(log, 'fileop:move');
  });

  group('the novel being browsed, with its episode open', () {
    const novelPath = '/library/narou_n1';

    /// The panel inside [folder] with that folder's episode open. The listing
    /// and the episode watch the folder's database, as they do in the app, so
    /// releasing it under them would make them open it again: a lock on
    /// Windows, and a folder recreated at the old path elsewhere.
    Future<void> pumpBrowsing(
      WidgetTester tester, {
      required List<String> log,
      String folder = novelPath,
      TtsPlaybackSession? playback,
      ValueListenable<bool>? shown,
    }) async {
      final fs = _RecordingFileSystemService(log)
        ..orgFolderTree = ['/library/完結済み'];
      final registry = PerFolderDbRegistry(
        audioFactory: (folder) => _OpenLoggingTtsAudioDatabase(log, folder),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            currentDirectoryProvider.overrideWith(
              () => _TestCurrentDirectoryNotifier(folder),
            ),
            libraryPathProvider.overrideWithValue('/library'),
            allNovelsProvider.overrideWith(
              (ref) => [_novel('narou_n1', 'テスト小説')],
            ),
            fileSystemServiceProvider.overrideWithValue(fs),
            novelDeleteServiceProvider.overrideWith(
              (ref) async => _LoggingNovelDeleteService(log),
            ),
            if (playback != null)
              ttsPlaybackSessionProvider.overrideWithValue(playback),
            // As the real listing does for a folder with a tts_audio.db.
            directoryContentsProvider.overrideWith((ref) async {
              final dir = ref.watch(currentDirectoryProvider)!;
              if (p.split(dir).contains('narou_n1')) {
                final db = ref.watch(
                  ttsAudioDatabaseProvider(folderDbKey(dir)),
                );
                try {
                  await db.database;
                } on StateError {
                  // Listed without statuses.
                }
              }
              return DirectoryContents(
                files: [FileEntry(name: '0001.txt', path: '$dir/0001.txt')],
                subdirectories: const [],
              );
            }),
            perFolderDbRegistryProvider.overrideWithValue(registry),
          ],
          child: MaterialApp(
            locale: const Locale('ja'),
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: Column(
                children: [
                  Expanded(
                    child: ValueListenableBuilder(
                      valueListenable: shown ?? ValueNotifier(true),
                      builder: (_, shown, _) => shown
                          ? const FileBrowserPanel()
                          : const SizedBox.shrink(),
                    ),
                  ),
                  // As the text viewer does for the open episode.
                  Consumer(
                    builder: (context, ref, _) {
                      final selected = ref.watch(selectedFileProvider);
                      if (selected != null) {
                        ref.watch(ttsAudioStateProvider(selected.path));
                      }
                      if (playback != null) {
                        ref.watch(ttsPlaybackSessionProvider);
                      }
                      return const SizedBox.shrink();
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      ProviderScope.containerOf(tester.element(find.byType(FileBrowserPanel)))
          .read(selectedFileProvider.notifier)
          .selectFile(FileEntry(name: '0001.txt', path: '$folder/0001.txt'));
      await tester.pumpAndSettle();
      expect(log, contains('open:$folder'));
    }

    Future<void> chooseFromMenu(WidgetTester tester, String item) async {
      await tester.tap(find.byKey(const Key('file_browser_novel_menu_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(item));
      await tester.pumpAndSettle();
    }

    testWidgets('a move does not reopen its database until it has moved', (
      tester,
    ) async {
      final log = <String>[];
      await pumpBrowsing(tester, log: log);

      await chooseFromMenu(tester, '移動');
      log.clear();
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      expect(log, contains('fileop:moved'));
      expect(log, isNot(contains('open:$novelPath')), reason: '$log');
    });

    testWidgets('a move closes the subfolder being browsed first', (
      tester,
    ) async {
      const subfolder = '$novelPath/part2';
      final log = <String>[];
      await pumpBrowsing(tester, log: log, folder: subfolder);

      await chooseFromMenu(tester, '移動');
      log.clear();
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      expect(log, contains('fileop:moved'));
      expect(log, isNot(contains('open:$subfolder')), reason: '$log');
      expect(log.indexOf('close:audio'), isNonNegative, reason: '$log');
      expect(
        log.indexOf('close:audio'),
        lessThan(log.indexOf('fileop:move')),
        reason: '$log',
      );
    });

    for (final (item, confirm, fileOp) in [
      ('移動', find.text('完結済み'), 'fileop:move'),
      ('削除', find.widgetWithText(TextButton, '削除'), 'fileop:delete'),
    ]) {
      testWidgets('$item waits for read-aloud to finish shutting down', (
        tester,
      ) async {
        // Its shutdown still writes to the folder's database.
        final log = <String>[];
        final playback = _EndingPlaybackSession();
        await pumpBrowsing(tester, log: log, playback: playback);

        await chooseFromMenu(tester, item);
        await tester.tap(confirm);
        await tester.pumpAndSettle(const Duration(milliseconds: 20));
        expect(log, isNot(contains(fileOp)));

        playback.finish();
        await tester.pumpAndSettle(const Duration(milliseconds: 20));
        expect(log, contains(fileOp));
        // Let the pretend move run to its end.
        await tester.pump(const Duration(milliseconds: 50));
      });
    }

    testWidgets('a confirmed delete goes on when the drawer is closed', (
      tester,
    ) async {
      final log = <String>[];
      final playback = _EndingPlaybackSession();
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await pumpBrowsing(tester, log: log, playback: playback, shown: shown);

      await chooseFromMenu(tester, '削除');
      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();
      shown.value = false;
      await tester.pumpAndSettle();
      playback.finish();
      await tester.pumpAndSettle();

      expect(log, contains('fileop:delete'));
    });

    testWidgets('a move that fails while still getting ready reopens both and '
        'says so, even with the drawer closed', (tester) async {
      final log = <String>[];
      final playback = _EndingPlaybackSession();
      final shown = ValueNotifier(true);
      addTearDown(shown.dispose);
      await pumpBrowsing(tester, log: log, playback: playback, shown: shown);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(FileBrowserPanel)),
      );

      await chooseFromMenu(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();
      shown.value = false;
      await tester.pumpAndSettle();
      playback.fail();
      await tester.pumpAndSettle();

      expect(log, isNot(contains('fileop:move')));
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_slashed(container.read(currentDirectoryProvider)!), novelPath);
      expect(
        _slashed(container.read(selectedFileProvider)!.path),
        '$novelPath/0001.txt',
      );
    });

    testWidgets('its database stays open while read-aloud shuts down', (
      tester,
    ) async {
      final log = <String>[];
      final playback = _EndingPlaybackSession();
      await pumpBrowsing(tester, log: log, playback: playback);

      await chooseFromMenu(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle();
      expect(log, isNot(contains('close:audio')));

      playback.finish();
      await tester.pumpAndSettle(const Duration(milliseconds: 20));
      expect(log, contains('fileop:move'));
      await tester.pump(const Duration(milliseconds: 50));
    });

    testWidgets('a move does not wait for read-aloud of another novel', (
      tester,
    ) async {
      final log = <String>[];
      await pumpBrowsing(tester, log: log, playback: _EndingPlaybackSession());
      ProviderScope.containerOf(tester.element(find.byType(FileBrowserPanel)))
          .read(selectedFileProvider.notifier)
          .selectFile(
            const FileEntry(name: '0001.txt', path: '/library/他/0001.txt'),
          );
      await tester.pumpAndSettle();

      await chooseFromMenu(tester, '移動');
      await tester.tap(find.text('完結済み'));
      await tester.pumpAndSettle(const Duration(milliseconds: 20));

      expect(log, contains('fileop:move'));
      await tester.pump(const Duration(milliseconds: 50));
    });
  });

  testWidgets('rename closes all per-folder handles before renameDirectory', (
    tester,
  ) async {
    final log = <String>[];
    final fs = _RecordingFileSystemService(log);
    await tester.pumpWidget(
      _panel(
        currentDir: '/library',
        libraryPath: '/library',
        fs: fs,
        log: log,
        registry: _fakeRegistry(log, '/library/完結済み'),
        subdirectories: const [
          DirectoryEntry(name: '完結済み', path: '/library/完結済み'),
        ],
      ),
    );
    await tester.pumpAndSettle();

    await tester.tapAt(
      tester.getCenter(find.text('完結済み')),
      buttons: kSecondaryButton,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('フォルダ名変更'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '完結');
    await tester.pumpAndSettle();
    await tester.tap(find.text('変更'));
    await tester.pumpAndSettle();

    _expectClosesBeforeFileOp(log, 'fileop:rename');
  });

  testWidgets(
    'empty-folder delete closes all per-folder handles before delete',
    (tester) async {
      final log = <String>[];
      final fs = _RecordingFileSystemService(log);
      await tester.pumpWidget(
        _panel(
          currentDir: '/library',
          libraryPath: '/library',
          fs: fs,
          log: log,
          registry: _fakeRegistry(log, '/library/完結済み'),
          subdirectories: const [
            DirectoryEntry(name: '完結済み', path: '/library/完結済み'),
          ],
        ),
      );
      await tester.pumpAndSettle();

      await tester.tapAt(
        tester.getCenter(find.text('完結済み')),
        buttons: kSecondaryButton,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('削除'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('削除'),
        ),
      );
      await tester.pumpAndSettle();

      _expectClosesBeforeFileOp(log, 'fileop:deleteEmpty');
    },
  );
}
