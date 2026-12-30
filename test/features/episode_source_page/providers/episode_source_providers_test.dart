import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:novel_viewer/features/episode_cache/data/episode_cache_database.dart';
import 'package:novel_viewer/features/episode_cache/data/episode_cache_repository.dart';
import 'package:novel_viewer/features/episode_cache/domain/episode_cache.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory library;
  late String novelDir;
  late ProviderContainer container;
  final work = Uri.parse('https://kakuyomu.jp/works/1');

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    library = Directory.systemTemp.createTempSync('episode_source_');
    addTearDown(() => library.deleteSync(recursive: true));
    novelDir = p.join(library.path, 'kakuyomu_1');
    Directory(novelDir).createSync();
    Directory(p.join(library.path, 'aozora_2')).createSync();

    NovelMetadata novel(String site, String id, String url) => NovelMetadata(
      siteType: site,
      novelId: id,
      title: '作品',
      url: url,
      folderName: '${site}_$id',
      episodeCount: 2,
      downloadedAt: DateTime(2026),
    );
    container = ProviderContainer(
      overrides: [
        libraryPathProvider.overrideWithValue(library.path),
        allNovelsProvider.overrideWith(
          (ref) => [
            novel('kakuyomu', '1', '$work'),
            novel('aozora', '2', 'https://www.aozora.gr.jp/1.html'),
          ],
        ),
        currentDirectoryProvider.overrideWith(
          () => CurrentDirectoryNotifier(library.path),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(allNovelsProvider.future);
  });

  void open(String dir, String name) => container
      .read(selectedFileProvider.notifier)
      .selectFile(FileEntry(name: name, path: p.join(dir, name)));

  Future<void> saveEpisodes() async {
    final db = EpisodeCacheDatabase(novelDir);
    for (final i in [1, 2]) {
      await EpisodeCacheRepository(db).upsert(
        EpisodeCache(
          url: '$work/episodes/$i',
          episodeIndex: i,
          title: '第$i話',
          lastModified: null,
          downloadedAt: DateTime(2026),
        ),
      );
    }
    await db.close();
  }

  Future<Uri?> resolve() => container.read(resolveEpisodeSourceProvider)();

  File dbFile() => File(p.join(novelDir, 'episode_cache.db'));

  test('nothing is offered while no episode is open', () async {
    expect(container.read(episodeSourceWorkUriProvider), isNull);
    expect(await resolve(), isNull);
  });

  test('the open episode decides, not where the browser is', () async {
    await saveEpisodes();
    open(novelDir, '2_第2話.txt');
    container
        .read(currentDirectoryProvider.notifier)
        .setDirectory(p.join(library.path, 'aozora_2'));

    expect(container.read(episodeSourceWorkUriProvider), work);
    expect(await resolve(), Uri.parse('$work/episodes/2'));
  });

  test('a novel from another site is not offered', () {
    open(p.join(library.path, 'aozora_2'), '1_作品.txt');
    expect(container.read(episodeSourceWorkUriProvider), isNull);
  });

  test('a text outside any registered novel is not offered', () {
    open(library.path, 'メモ.txt');
    expect(container.read(episodeSourceWorkUriProvider), isNull);
  });

  test('a missing database is not created', () async {
    open(novelDir, '2_第2話.txt');
    expect(await resolve(), work);
    expect(dbFile().existsSync(), isFalse);
  });

  test('an unreadable database is reported, kept, and falls back', () async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    dbFile().writeAsStringSync('not a database' * 200);
    open(novelDir, '2_第2話.txt');

    expect(await resolve(), work);
    expect(records.map((r) => r.level), contains(Level.WARNING));
    expect(dbFile().existsSync(), isTrue);
  });

  test('a broken record of another episode does not matter', () async {
    await saveEpisodes();
    final db = await openDatabase(dbFile().path);
    await db.update(
      'episode_cache',
      {'downloaded_at': 'broken'},
      where: 'episode_index = 1',
    );
    await db.close();
    open(novelDir, '2_第2話.txt');

    expect(await resolve(), Uri.parse('$work/episodes/2'));
  });

  test('turning to another episode does not read the database', () async {
    final records = <LogRecord>[];
    final sub = Logger.root.onRecord.listen(records.add);
    addTearDown(sub.cancel);
    // Reading this would leave a warning behind.
    dbFile().writeAsStringSync('not a database' * 200);

    open(novelDir, '1_第1話.txt');
    expect(container.read(episodeSourceWorkUriProvider), work);
    open(novelDir, '2_第2話.txt');
    expect(container.read(episodeSourceWorkUriProvider), work);
    await pumpEventQueue();

    expect(records, isEmpty);
  });

  test('a handle another feature has open keeps working', () async {
    await saveEpisodes();
    final db = EpisodeCacheDatabase(novelDir);
    addTearDown(db.close);
    final repository = EpisodeCacheRepository(db);
    expect(await repository.getAllAsMap(), hasLength(2));

    open(novelDir, '1_第1話.txt');
    expect(await resolve(), Uri.parse('$work/episodes/1'));

    expect(await repository.getAllAsMap(), hasLength(2));
  });
}
