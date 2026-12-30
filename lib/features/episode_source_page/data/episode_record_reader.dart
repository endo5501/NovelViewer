import 'dart:io';

import 'package:novel_viewer/features/episode_cache/domain/episode_cache.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

/// Reads the records numbered [episodeIndex] of the novel in [folderPath] over
/// a connection of its own, closed again before this returns. There can be
/// several: records of episodes the site no longer has stay behind.
///
/// Not the shared per-folder handle: that one creates the database when it is
/// missing, resets it when it cannot be read, and would stay open — and keep
/// the folder locked on Windows — for as long as the reader stays. Closing it
/// here instead could pull it out from under a running download.
Future<List<EpisodeCache>> readEpisodeRecords(
  String folderPath,
  int episodeIndex,
) async {
  final path = p.join(folderPath, 'episode_cache.db');
  if (!File(path).existsSync()) return const [];

  final db = await openDatabase(path, readOnly: true, singleInstance: false);
  try {
    return [
      for (final row in await db.query(
        'episode_cache',
        where: 'episode_index = ?',
        whereArgs: [episodeIndex],
      ))
        EpisodeCache.fromMap(row),
    ];
  } finally {
    await db.close();
  }
}
