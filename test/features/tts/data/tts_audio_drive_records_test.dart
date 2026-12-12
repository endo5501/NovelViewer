import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/tts_drive_baseline.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The records of each episode's exchanges with Google Drive (spec
/// tts-audio-storage, change tts-audio-drive-transfer).
void main() {
  late Directory tempDir;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('tts_drive_records_test_');
    database = TtsAudioDatabase(tempDir.path);
    repository = TtsAudioRepository(database);
  });

  tearDown(() async {
    await database.close();
    tempDir.deleteSync(recursive: true);
  });

  Future<int> episodeWithSegments(String fileName, {int count = 3}) async {
    final id = await repository.createEpisode(
      fileName: fileName,
      sampleRate: 24000,
      status: TtsEpisodeStatus.completed,
      textHash: 'text-hash',
    );
    for (var i = 0; i < count; i++) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: '文$i。',
        textOffset: i * 3,
        textLength: 3,
        audioData: Uint8List.fromList([i, i]),
        sampleCount: 1,
      );
    }
    return id;
  }

  TtsDriveBaseline baseline({String versionId = 'v1'}) => TtsDriveBaseline(
    versionId: versionId,
    textHash: 'text-hash',
    exchangedAt: DateTime.utc(2026, 12, 10, 9),
    segments: const [
      TtsDriveBaselineSegment(
        index: 0,
        text: '文0。',
        skip: false,
        memo: null,
        refWav: 'voice_a.wav',
        audio: 'h0',
      ),
      TtsDriveBaselineSegment(
        index: 1,
        text: '文1。',
        skip: true,
        memo: 'メモ',
        refWav: null,
        audio: null,
      ),
    ],
  );

  group('schema (3.1)', () {
    test('a new database is at version 5 with the record tables', () async {
      final db = await database.database;

      expect(await db.getVersion(), 5);
      final tables = [
        for (final row in await db.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table'",
        ))
          row['name'] as String,
      ];
      expect(tables, contains('tts_drive_baselines'));
      expect(tables, contains('tts_segment_drive_audio'));
    });

    test(
      'a v4 database gains empty record tables and keeps its rows',
      () async {
        final dbPath = '${tempDir.path}/tts_audio.db';
        // A v4 fixture: the migration's INPUT, so it has no record tables.
        final oldDb = await openDatabase(
          dbPath,
          version: 4,
          onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
          onCreate: (db, version) async {
            await db.execute('''
            CREATE TABLE tts_episodes (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              file_name TEXT NOT NULL UNIQUE,
              sample_rate INTEGER NOT NULL,
              status TEXT NOT NULL,
              ref_wav_path TEXT,
              text_hash TEXT,
              created_at TEXT NOT NULL,
              updated_at TEXT NOT NULL
            )
          ''');
            await db.execute('''
            CREATE TABLE tts_segments (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              episode_id INTEGER NOT NULL,
              segment_index INTEGER NOT NULL,
              text TEXT NOT NULL,
              text_offset INTEGER NOT NULL,
              text_length INTEGER NOT NULL,
              audio_data BLOB,
              sample_count INTEGER,
              ref_wav_path TEXT,
              memo TEXT,
              skip INTEGER NOT NULL DEFAULT 0,
              created_at TEXT NOT NULL,
              FOREIGN KEY (episode_id) REFERENCES tts_episodes(id) ON DELETE CASCADE
            )
          ''');
          },
        );
        final episodeId = await oldDb.insert('tts_episodes', {
          'file_name': '0001_a.txt',
          'sample_rate': 48000,
          'status': 'completed',
          'text_hash': 'abc',
          'created_at': '2026-01-01T00:00:00.000Z',
          'updated_at': '2026-01-01T00:00:00.000Z',
        });
        await oldDb.insert('tts_segments', {
          'episode_id': episodeId,
          'segment_index': 0,
          'text': '既存の文。',
          'text_offset': 0,
          'text_length': 5,
          'audio_data': Uint8List.fromList([1, 2]),
          'sample_count': 1,
          'skip': 1,
          'created_at': '2026-01-01T00:00:00.000Z',
        });
        await oldDb.close();

        final db = await database.database;

        expect(await db.getVersion(), 5);
        expect(await db.query('tts_drive_baselines'), isEmpty);
        expect(await db.query('tts_segment_drive_audio'), isEmpty);
        final segments = await db.query('tts_segments');
        expect(segments.single['text'], '既存の文。');
        expect(segments.single['skip'], 1);
        expect(await repository.findDriveBaseline(episodeId), isNull);
      },
    );
  });

  group('a stint on an older build', () {
    // An older build opens a v5 file without an onDowngrade: sqflite just
    // writes version 4 back, leaving the record tables in place. Records
    // kept through that stint may be stale (the older build changes audio
    // without forgetting its Drive MP3), and the tables already exist.
    test('reopening after it opens and drops the stale records', () async {
      final id = await episodeWithSegments('12_x.txt');
      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0'},
      );
      await (await database.database).setVersion(4);
      await database.close();

      final reopened = TtsAudioDatabase(tempDir.path);
      final again = TtsAudioRepository(reopened);
      try {
        expect(await (await reopened.database).getVersion(), 5);
        expect(await again.findDriveBaseline(id), isNull);
        expect(await again.getSegmentDriveAudio(id), isEmpty);
        expect(await again.getSegmentCount(id), 3);
      } finally {
        await reopened.close();
      }
    });
  });

  group('records (3.2)', () {
    test('an episode never exchanged has no baseline', () async {
      final id = await episodeWithSegments('3_x.txt');

      expect(await repository.findDriveBaseline(id), isNull);
      expect(await repository.getSegmentDriveAudio(id), isEmpty);
    });

    test('saving an exchange stores the baseline and segment MP3s', () async {
      final id = await episodeWithSegments('12_x.txt');

      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0', 2: 'h2'},
      );

      final stored = await repository.findDriveBaseline(id);
      expect(stored, baseline());
      expect(await repository.getSegmentDriveAudio(id), {0: 'h0', 2: 'h2'});
    });

    test('saving again replaces the earlier exchange', () async {
      final id = await episodeWithSegments('12_x.txt');
      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0', 1: 'h1'},
      );

      await repository.saveDriveExchange(
        id,
        baseline: baseline(versionId: 'v2'),
        segmentAudio: {2: 'h2b'},
      );

      expect((await repository.findDriveBaseline(id))!.versionId, 'v2');
      expect(await repository.getSegmentDriveAudio(id), {2: 'h2b'});
    });
  });

  group('invalidation (3.3)', () {
    late int id;

    setUp(() async {
      id = await episodeWithSegments('12_x.txt');
      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0', 1: 'h1', 2: 'h2'},
      );
    });

    test('new audio for a segment drops its source MP3', () async {
      await repository.updateSegmentAudio(id, 1, Uint8List.fromList([9]), 1);

      expect(await repository.getSegmentDriveAudio(id), {0: 'h0', 2: 'h2'});
    });

    test('new text, which drops the audio, drops its source MP3', () async {
      await repository.updateSegmentText(id, 1, '直した読み。');

      expect(await repository.getSegmentDriveAudio(id), {0: 'h0', 2: 'h2'});
    });

    test('deleting a segment drops its source MP3', () async {
      await repository.deleteSegment(id, 1);

      expect(await repository.getSegmentDriveAudio(id), {0: 'h0', 2: 'h2'});
    });

    test('skip, memo and reference changes keep the source MP3', () async {
      await repository.updateSegmentSkip(id, 1, true);
      await repository.updateSegmentMemo(id, 1, 'メモ');
      await repository.updateSegmentRefWavPath(id, 1, 'voice_b.wav');

      expect(await repository.getSegmentDriveAudio(id), {
        0: 'h0',
        1: 'h1',
        2: 'h2',
      });
    });

    test('the baseline is left as it was', () async {
      await repository.updateSegmentAudio(id, 1, Uint8List.fromList([9]), 1);

      expect(await repository.findDriveBaseline(id), baseline());
    });
  });

  group('lifetime with the episode (3.4)', () {
    test('deleting the episode deletes its records', () async {
      final id = await episodeWithSegments('12_x.txt');
      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0'},
      );

      await repository.deleteEpisode(id);

      final db = await database.database;
      expect(await db.query('tts_drive_baselines'), isEmpty);
      expect(await db.query('tts_segment_drive_audio'), isEmpty);
    });

    test('renaming the file keeps the records', () async {
      final id = await episodeWithSegments('3_x.txt');
      await repository.saveDriveExchange(
        id,
        baseline: baseline(),
        segmentAudio: {0: 'h0'},
      );

      await repository.renameFileName(from: '3_x.txt', to: '03_x.txt');

      final renamed = await repository.findEpisodeByFileName('03_x.txt');
      expect(await repository.findDriveBaseline(renamed!.id), baseline());
      expect(await repository.getSegmentDriveAudio(renamed.id), {0: 'h0'});
    });

    test('when the new name wins, the old records go', () async {
      final oldId = await episodeWithSegments('3_x.txt');
      await repository.saveDriveExchange(
        oldId,
        baseline: baseline(),
        segmentAudio: {0: 'h0'},
      );
      final newId = await episodeWithSegments('03_x.txt');

      await repository.renameFileName(from: '3_x.txt', to: '03_x.txt');

      expect(await repository.findDriveBaseline(oldId), isNull);
      expect(await repository.findDriveBaseline(newId), isNull);
      final db = await database.database;
      expect(await db.query('tts_segment_drive_audio'), isEmpty);
    });
  });
}
