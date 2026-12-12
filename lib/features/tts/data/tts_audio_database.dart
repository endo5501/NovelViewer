import 'package:logging/logging.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;

import '../../../shared/database/database_opener.dart';
import '../../../shared/database/db_connection_gate.dart';

class TtsAudioDatabase {
  static const _databaseName = 'tts_audio.db';
  static const _databaseVersion = 5;
  static final _log = Logger('tts.audio_db');

  final String _folderPath;
  late final DbConnectionGate<Database> _gate = DbConnectionGate<Database>(
    opener: _open,
    closer: (db) => db.close(),
  );

  TtsAudioDatabase(this._folderPath);

  Future<Database> get database => _gate.resource;

  Future<Database> _open() async {
    final path = p.join(_folderPath, _databaseName);
    final db = await openOrResetDatabase(
      path: path,
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onConfigure: _onConfigure,
      deleteOnFailure: true,
      logger: _log,
    );
    await _migrateAutoVacuum(db);
    return db;
  }

  Future<void> _migrateAutoVacuum(Database db) async {
    final mode =
        Sqflite.firstIntValue(await db.rawQuery('PRAGMA auto_vacuum')) ?? 0;
    // auto_vacuum: 0=NONE, 1=FULL, 2=INCREMENTAL
    if (mode != 2) {
      await db.execute('PRAGMA auto_vacuum = INCREMENTAL');
      await db.execute('VACUUM');
    }
  }

  /// Reclaims free pages from the database file.
  Future<void> reclaimSpace() async {
    final db = await database;
    await db.execute('PRAGMA incremental_vacuum(0)');
  }

  Future<void> _onConfigure(Database db) async {
    await db.execute('PRAGMA foreign_keys = ON');
    await db.execute('PRAGMA auto_vacuum = INCREMENTAL');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE tts_episodes (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        file_name TEXT NOT NULL UNIQUE,
        sample_rate INTEGER NOT NULL,
        status TEXT NOT NULL, -- 'generating', 'partial', 'completed'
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

    await db.execute('''
      CREATE UNIQUE INDEX idx_segments_episode_index
      ON tts_segments(episode_id, segment_index)
    ''');

    await _createDriveRecordTables(db);
  }

  /// The records of each episode's exchanges with Google Drive (design D3 of
  /// tts-audio-drive-transfer): the version last exchanged, and the Drive MP3
  /// each segment's audio came from or went to. Separate tables, so v5 adds
  /// them without rebuilding `tts_segments`.
  static Future<void> _createDriveRecordTables(Database db) async {
    await db.execute('''
      CREATE TABLE tts_drive_baselines (
        episode_id INTEGER PRIMARY KEY,
        version_id TEXT NOT NULL,
        text_hash TEXT NOT NULL,
        segments_json TEXT NOT NULL,
        exchanged_at TEXT NOT NULL,
        FOREIGN KEY (episode_id) REFERENCES tts_episodes(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE tts_segment_drive_audio (
        episode_id INTEGER NOT NULL,
        segment_index INTEGER NOT NULL,
        audio_hash TEXT NOT NULL,
        PRIMARY KEY (episode_id, segment_index),
        FOREIGN KEY (episode_id) REFERENCES tts_episodes(id) ON DELETE CASCADE
      )
    ''');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      await db.execute('ALTER TABLE tts_episodes ADD COLUMN text_hash TEXT');
    }
    if (oldVersion < 3) {
      await db.execute('''
        CREATE TABLE tts_segments_new (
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
          created_at TEXT NOT NULL,
          FOREIGN KEY (episode_id) REFERENCES tts_episodes(id) ON DELETE CASCADE
        )
      ''');
      await db.execute('''
        INSERT INTO tts_segments_new
          (id, episode_id, segment_index, text, text_offset, text_length,
           audio_data, sample_count, ref_wav_path, created_at)
        SELECT id, episode_id, segment_index, text, text_offset, text_length,
               audio_data, sample_count, ref_wav_path, created_at
        FROM tts_segments
      ''');
      await db.execute('DROP TABLE tts_segments');
      await db.execute('ALTER TABLE tts_segments_new RENAME TO tts_segments');
      await db.execute('''
        CREATE UNIQUE INDEX idx_segments_episode_index
        ON tts_segments(episode_id, segment_index)
      ''');
    }
    if (oldVersion < 4) {
      // Runs after the v3 rebuild above, so it lands on the rebuilt table
      // when upgrading from v2 or earlier. NOT NULL with a DEFAULT is the
      // one form SQLite's ADD COLUMN accepts, so no table rebuild is needed
      // and every existing row reads as not skipped.
      await db.execute(
        'ALTER TABLE tts_segments ADD COLUMN skip INTEGER NOT NULL DEFAULT 0',
      );
    }
    if (oldVersion < 5) {
      // The tables are already there when this file was v5 before an older
      // build wrote version 4 back over it (it has no onDowngrade). Whatever
      // they hold may be stale: that build changed audio without forgetting
      // the Drive MP3 behind it. Start them afresh; the episodes then count
      // as never exchanged, which only costs a confirmation.
      await db.execute('DROP TABLE IF EXISTS tts_drive_baselines');
      await db.execute('DROP TABLE IF EXISTS tts_segment_drive_audio');
      await _createDriveRecordTables(db);
    }
  }

  /// Holds the first open until an earlier handle on this file has closed;
  /// see [DbConnectionGate.deferOpenUntil].
  void deferOpenUntil(Future<void> previousClose) =>
      _gate.deferOpenUntil(previousClose);

  Future<void> close() => _gate.close();
}
