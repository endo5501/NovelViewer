import 'dart:typed_data';

import 'package:sqflite/sqflite.dart';

import '../domain/tts_drive_baseline.dart';
import '../domain/tts_episode.dart';
import '../domain/tts_episode_status.dart';
import '../domain/tts_segment.dart';
import 'tts_audio_database.dart';

class TtsAudioRepository {
  final TtsAudioDatabase _database;
  final void Function()? _onEpisodeDeleted;

  /// [onEpisodeDeleted] is invoked after `deleteEpisode` finishes. The
  /// streaming/edit/UI layer wires this to `VacuumLifecycle.markDirty(folder)`
  /// so the underlying SQLite file is reclaimed at app exit instead of
  /// blocking the UI thread inside the delete call.
  TtsAudioRepository(this._database, {void Function()? onEpisodeDeleted})
    : _onEpisodeDeleted = onEpisodeDeleted;

  Future<int> createEpisode({
    required String fileName,
    required int sampleRate,
    required TtsEpisodeStatus status,
    String? refWavPath,
    String? textHash,
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    return db.insert('tts_episodes', {
      'file_name': fileName,
      'sample_rate': sampleRate,
      'status': status.toDb(),
      'ref_wav_path': refWavPath,
      'text_hash': textHash,
      'created_at': now,
      'updated_at': now,
    });
  }

  Future<void> updateEpisodeStatus(
    int episodeId,
    TtsEpisodeStatus status,
  ) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'tts_episodes',
      {'status': status.toDb(), 'updated_at': now},
      where: 'id = ?',
      whereArgs: [episodeId],
    );
  }

  Future<void> updateEpisodeTextHash(int episodeId, String textHash) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.update(
      'tts_episodes',
      {'text_hash': textHash, 'updated_at': now},
      where: 'id = ?',
      whereArgs: [episodeId],
    );
  }

  Future<TtsEpisode?> findEpisodeByFileName(String fileName) async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_episodes',
      where: 'file_name = ?',
      whereArgs: [fileName],
      limit: 1,
    );
    return rows.isEmpty ? null : TtsEpisode.fromRow(rows.first);
  }

  Future<void> insertSegment({
    required int episodeId,
    required int segmentIndex,
    required String text,
    required int textOffset,
    required int textLength,
    Uint8List? audioData,
    int? sampleCount,
    String? refWavPath,
    bool skip = false,
  }) async {
    final db = await _database.database;
    final now = DateTime.now().toUtc().toIso8601String();
    await db.insert('tts_segments', {
      'episode_id': episodeId,
      'segment_index': segmentIndex,
      'text': text,
      'text_offset': textOffset,
      'text_length': textLength,
      'audio_data': audioData,
      'sample_count': sampleCount,
      'ref_wav_path': refWavPath,
      'skip': skip ? 1 : 0,
      'created_at': now,
    });
  }

  Future<List<TtsSegment>> getSegments(int episodeId) async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_segments',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
      orderBy: 'segment_index ASC',
    );
    return [for (final row in rows) TtsSegment.fromRow(row)];
  }

  Future<TtsSegment> getSegmentByIndex(int episodeId, int segmentIndex) async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_segments',
      where: 'episode_id = ? AND segment_index = ?',
      whereArgs: [episodeId, segmentIndex],
      limit: 1,
    );
    return TtsSegment.fromRow(rows.first);
  }

  Future<int> getSegmentCount(int episodeId) async {
    final db = await _database.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM tts_segments WHERE episode_id = ?',
      [episodeId],
    );
    return result.first['count'] as int;
  }

  Future<void> updateSegmentText(
    int episodeId,
    int segmentIndex,
    String newText,
  ) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.update(
        'tts_segments',
        {'text': newText, 'audio_data': null, 'sample_count': null},
        where: 'episode_id = ? AND segment_index = ?',
        whereArgs: [episodeId, segmentIndex],
      );
      await _dropSegmentDriveAudio(txn, episodeId, segmentIndex);
    });
  }

  Future<void> updateSegmentAudio(
    int episodeId,
    int segmentIndex,
    Uint8List audioData,
    int sampleCount,
  ) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.update(
        'tts_segments',
        {'audio_data': audioData, 'sample_count': sampleCount},
        where: 'episode_id = ? AND segment_index = ?',
        whereArgs: [episodeId, segmentIndex],
      );
      await _dropSegmentDriveAudio(txn, episodeId, segmentIndex);
    });
  }

  Future<void> updateSegmentRefWavPath(
    int episodeId,
    int segmentIndex,
    String? refWavPath,
  ) async {
    final db = await _database.database;
    await db.update(
      'tts_segments',
      {'ref_wav_path': refWavPath},
      where: 'episode_id = ? AND segment_index = ?',
      whereArgs: [episodeId, segmentIndex],
    );
  }

  Future<void> updateSegmentMemo(
    int episodeId,
    int segmentIndex,
    String? memo,
  ) async {
    final db = await _database.database;
    await db.update(
      'tts_segments',
      {'memo': memo},
      where: 'episode_id = ? AND segment_index = ?',
      whereArgs: [episodeId, segmentIndex],
    );
  }

  /// Sets whether a segment is excluded from synthesis, playback and export.
  ///
  /// Deliberately leaves `audio_data` and `sample_count` untouched: skipping
  /// is a one-click action, so it must be reversible without regenerating.
  Future<void> updateSegmentSkip(
    int episodeId,
    int segmentIndex,
    bool skip,
  ) async {
    final db = await _database.database;
    await db.update(
      'tts_segments',
      {'skip': skip ? 1 : 0},
      where: 'episode_id = ? AND segment_index = ?',
      whereArgs: [episodeId, segmentIndex],
    );
  }

  Future<void> deleteSegment(int episodeId, int segmentIndex) async {
    final db = await _database.database;
    await db.transaction((txn) async {
      await txn.delete(
        'tts_segments',
        where: 'episode_id = ? AND segment_index = ?',
        whereArgs: [episodeId, segmentIndex],
      );
      await _dropSegmentDriveAudio(txn, episodeId, segmentIndex);
    });
  }

  /// Forgets which Drive MP3 a segment's audio came from, because the audio
  /// changed: the segment must be encoded afresh the next time it is written
  /// to Drive, and counts as changed on this device until then.
  static Future<void> _dropSegmentDriveAudio(
    DatabaseExecutor txn,
    int episodeId,
    int segmentIndex,
  ) => txn.delete(
    'tts_segment_drive_audio',
    where: 'episode_id = ? AND segment_index = ?',
    whereArgs: [episodeId, segmentIndex],
  );

  /// The version of episode [episodeId] last exchanged with Drive, or null
  /// when it never was.
  Future<TtsDriveBaseline?> findDriveBaseline(int episodeId) async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_drive_baselines',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.first;
    return TtsDriveBaseline(
      versionId: row['version_id'] as String,
      textHash: row['text_hash'] as String,
      segments: TtsDriveBaseline.decodeSegments(row['segments_json'] as String),
      exchangedAt: DateTime.parse(row['exchanged_at'] as String),
    );
  }

  /// The Drive MP3 (its SHA-256) each segment's audio came from or went to,
  /// by segment index. Segments whose audio changed since are absent.
  Future<Map<int, String>> getSegmentDriveAudio(int episodeId) async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_segment_drive_audio',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
    );
    return {
      for (final row in rows)
        row['segment_index'] as int: row['audio_hash'] as String,
    };
  }

  /// Records a finished exchange with Drive: [baseline] becomes the version
  /// to compare against, and [segmentAudio] the Drive MP3 of each segment,
  /// replacing what was recorded before.
  Future<void> saveDriveExchange(
    int episodeId, {
    required TtsDriveBaseline baseline,
    required Map<int, String> segmentAudio,
  }) async {
    final db = await _database.database;
    await db.transaction(
      (txn) => writeDriveExchange(
        txn,
        episodeId,
        baseline: baseline,
        segmentAudio: segmentAudio,
      ),
    );
  }

  /// [saveDriveExchange] inside a transaction the caller holds.
  static Future<void> writeDriveExchange(
    DatabaseExecutor txn,
    int episodeId, {
    required TtsDriveBaseline baseline,
    required Map<int, String> segmentAudio,
  }) async {
    await txn.insert('tts_drive_baselines', {
      'episode_id': episodeId,
      'version_id': baseline.versionId,
      'text_hash': baseline.textHash,
      'segments_json': TtsDriveBaseline.encodeSegments(baseline.segments),
      'exchanged_at': baseline.exchangedAt.toUtc().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);
    await txn.delete(
      'tts_segment_drive_audio',
      where: 'episode_id = ?',
      whereArgs: [episodeId],
    );
    for (final MapEntry(key: index, value: hash) in segmentAudio.entries) {
      await txn.insert('tts_segment_drive_audio', {
        'episode_id': episodeId,
        'segment_index': index,
        'audio_hash': hash,
      });
    }
  }

  /// Number of segments that actually hold a recording.
  ///
  /// Distinct from [getGeneratedSegmentCount], which also counts skipped
  /// segments as satisfied. Use this one to answer "is there any audio at
  /// all?" — a skipped segment contributes nothing playable or exportable.
  Future<int> getAudioSegmentCount(int episodeId) async {
    final db = await _database.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM tts_segments '
      'WHERE episode_id = ? AND audio_data IS NOT NULL',
      [episodeId],
    );
    return result.first['count'] as int;
  }

  /// Number of segments that need no further work: those holding audio, plus
  /// those the user (or a blank synthesis input) marked as skipped.
  ///
  /// Skipped segments never acquire audio by design, so counting audio alone
  /// would leave any episode containing a skip permanently "partial".
  Future<int> getGeneratedSegmentCount(int episodeId) async {
    final db = await _database.database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) as count FROM tts_segments '
      'WHERE episode_id = ? AND (audio_data IS NOT NULL OR skip = 1)',
      [episodeId],
    );
    return result.first['count'] as int;
  }

  Future<Map<String, TtsEpisodeStatus>> getAllEpisodeStatuses() async {
    final db = await _database.database;
    final rows = await db.query(
      'tts_episodes',
      columns: ['file_name', 'status'],
    );
    return {
      for (final row in rows)
        row['file_name'] as String: TtsEpisodeStatus.fromDb(
          row['status'] as String,
        ),
    };
  }

  Future<void> deleteEpisode(int episodeId) async {
    final db = await _database.database;
    await db.delete('tts_episodes', where: 'id = ?', whereArgs: [episodeId]);
    // Defer reclaim to app exit via VacuumLifecycle to avoid blocking the
    // UI thread (incremental_vacuum on a 100MB+ DB stalls hundreds of ms).
    _onEpisodeDeleted?.call();
  }

  /// Moves the TTS episode of the episode file [from] to [to], after a download
  /// renamed that file on disk. Its segments follow through `episode_id`.
  ///
  /// When [to] already has an episode, that one wins: [to] is the file as it
  /// is now. The episode under [from] is deleted, its segments with it by the
  /// foreign key's cascade, and reclamation is scheduled as for any deletion.
  Future<void> renameFileName({
    required String from,
    required String to,
  }) async {
    final db = await _database.database;
    final deleted = await db.transaction((txn) async {
      final existing = await txn.query(
        'tts_episodes',
        columns: ['id'],
        where: 'file_name = ?',
        whereArgs: [to],
        limit: 1,
      );
      if (existing.isEmpty) {
        await txn.update(
          'tts_episodes',
          {'file_name': to},
          where: 'file_name = ?',
          whereArgs: [from],
        );
        return 0;
      }
      return txn.delete(
        'tts_episodes',
        where: 'file_name = ?',
        whereArgs: [from],
      );
    });
    if (deleted > 0) _onEpisodeDeleted?.call();
  }
}
