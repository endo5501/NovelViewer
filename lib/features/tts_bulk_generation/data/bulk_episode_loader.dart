import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../../shared/utils/content_hash.dart';
import '../../file_browser/data/file_system_service.dart';
import '../../text_viewer/data/text_file_reader.dart';
import '../../tts/data/text_segmenter.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../domain/bulk_episode.dart';

final _log = Logger('tts.bulk');

/// Lists the episodes directly in [folderPath], in the file browser's order.
///
/// Episodes are matched to their stored audio by file name, as playback does,
/// so files without an episode number take part too. A file that cannot be
/// read is left out.
Future<List<BulkEpisode>> loadBulkEpisodes({
  required String folderPath,
  required TtsAudioRepository repository,
  required TextSegmenter segmenter,
}) async {
  final files = FileSystemService();
  final coverage = await repository.getEpisodeCoverage();
  return [
    for (final file in files.sortByNumericPrefix(
      await files.listTextFiles(folderPath),
    ))
      ?await _judge(file.path, coverage, repository, segmenter),
  ];
}

/// The episode of [fileName] as [loadBulkEpisodes] lists it, or null when it
/// cannot be read.
Future<BulkEpisode?> loadBulkEpisode({
  required String folderPath,
  required String fileName,
  required TtsAudioRepository repository,
  required TextSegmenter segmenter,
}) async => _judge(
  p.join(folderPath, fileName),
  await repository.getEpisodeCoverage(),
  repository,
  segmenter,
);

Future<BulkEpisode?> _judge(
  String path,
  Map<String, StoredCoverage> coverage,
  TtsAudioRepository repository,
  TextSegmenter segmenter,
) async {
  final String text;
  try {
    text = await TextFileReader().readFile(path);
  } on FileSystemException catch (e) {
    _log.warning('Left out an unreadable episode: $e');
    return null;
  }
  final fileName = p.basename(path);
  final stored = coverage[fileName];
  final textHash = computeContentHash(text);
  if (stored != null && stored.textHash == null) {
    // Stored before hashes were, and taken to match, as the edit screen does.
    // Playback discards an episode without a hash, so one listed as finished
    // must be given it.
    final episode = await repository.findEpisodeByFileName(fileName);
    if (episode != null) {
      await repository.updateEpisodeTextHash(episode.id, textHash);
    }
  }
  final total = segmenter.splitIntoSentences(text).length;
  return BulkEpisode(
    fileName: fileName,
    path: path,
    state: bulkEpisodeState(textHash: textHash, total: total, stored: stored),
    satisfied: stored?.satisfied ?? 0,
    total: total,
  );
}
