import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/bulk_episode_loader.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory folder;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    folder = Directory.systemTemp.createTempSync('bulk_loader_');
    database = TtsAudioDatabase(folder.path);
    repository = TtsAudioRepository(database);
  });

  tearDown(() async {
    await database.close();
    folder.deleteSync(recursive: true);
  });

  const text = '文1。文2。文3。';

  Future<void> store(
    String fileName, {
    required int audio,
    int skipped = 0,
    String? hashOf = text,
    TtsEpisodeStatus status = TtsEpisodeStatus.partial,
  }) async {
    final id = await repository.createEpisode(
      fileName: fileName,
      sampleRate: 24000,
      status: status,
      textHash: hashOf == null ? null : computeContentHash(hashOf),
    );
    for (var i = 0; i < audio + skipped; i++) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: '文${i + 1}。',
        textOffset: i * 3,
        textLength: 3,
        audioData: i < audio ? Uint8List(4) : null,
        sampleCount: i < audio ? 2 : null,
        skip: i >= audio,
      );
    }
  }

  Future<List<BulkEpisode>> load() => loadBulkEpisodes(
    folderPath: folder.path,
    repository: repository,
    segmenter: const TextSegmenter(),
  );

  test('lists the episodes in file order with their state', () async {
    for (final name in [
      '003.txt',
      '001.txt',
      '002.txt',
      '004.txt',
      '005.txt',
      '006.txt',
      'あとがき.txt',
    ]) {
      File(p.join(folder.path, name)).writeAsStringSync(text);
    }
    await store('002.txt', audio: 1);
    // The mark an older version left on a finished episode is not trusted.
    await store('003.txt', audio: 3);
    await store('004.txt', audio: 2, skipped: 1);
    await store('005.txt', audio: 3, hashOf: '改稿前。');
    await store('006.txt', audio: 3, hashOf: null);

    final episodes = await load();

    expect(
      [for (final e in episodes) (e.fileName, e.state, e.satisfied, e.total)],
      [
        ('001.txt', BulkEpisodeState.none, 0, 3),
        ('002.txt', BulkEpisodeState.partial, 1, 3),
        ('003.txt', BulkEpisodeState.completed, 3, 3),
        ('004.txt', BulkEpisodeState.completed, 3, 3),
        ('005.txt', BulkEpisodeState.textDiffers, 3, 3),
        ('006.txt', BulkEpisodeState.completed, 3, 3),
        ('あとがき.txt', BulkEpisodeState.none, 0, 3),
      ],
    );
    expect(episodes.first.path, p.join(folder.path, '001.txt'));
  });

  test(
    'gives an episode without a text hash the one it is judged by',
    () async {
      // Playback discards an episode without one, as if its text had changed.
      File(p.join(folder.path, '001.txt')).writeAsStringSync(text);
      await store('001.txt', audio: 3, hashOf: null);

      await load();

      final episode = await repository.findEpisodeByFileName('001.txt');
      expect(episode?.textHash, computeContentHash(text));
    },
  );

  test('one episode is judged as in the list', () async {
    for (final name in ['001.txt', '002.txt']) {
      File(p.join(folder.path, name)).writeAsStringSync(text);
    }
    await store('002.txt', audio: 1);

    Future<BulkEpisode?> one(String fileName) => loadBulkEpisode(
      folderPath: folder.path,
      fileName: fileName,
      repository: repository,
      segmenter: const TextSegmenter(),
    );

    final episode = await one('002.txt');
    expect(episode?.state, BulkEpisodeState.partial);
    expect((episode?.satisfied, episode?.total), (1, 3));
    expect(await one('gone.txt'), isNull);
  });

  test('orders by episode number like the file browser', () async {
    for (final name in ['10_c.txt', '2_b.txt', '1_a.txt']) {
      File(p.join(folder.path, name)).writeAsStringSync(text);
    }

    expect(
      [for (final e in await load()) e.fileName],
      ['1_a.txt', '2_b.txt', '10_c.txt'],
    );
  });

  test('a folder without episodes gives an empty list', () async {
    expect(await load(), isEmpty);
  });
}
