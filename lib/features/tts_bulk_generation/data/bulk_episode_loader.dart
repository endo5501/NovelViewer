import 'dart:io';

import 'package:logging/logging.dart';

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
  final reader = TextFileReader();
  final episodes = <BulkEpisode>[];
  for (final file in files.sortByNumericPrefix(
    await files.listTextFiles(folderPath),
  )) {
    final String text;
    try {
      text = await reader.readFile(file.path);
    } on FileSystemException catch (e) {
      _log.warning('Left out an unreadable episode: $e');
      continue;
    }
    final total = segmenter.splitIntoSentences(text).length;
    final stored = coverage[file.name];
    episodes.add(
      BulkEpisode(
        fileName: file.name,
        path: file.path,
        state: bulkEpisodeState(
          textHash: computeContentHash(text),
          total: total,
          stored: stored,
        ),
        satisfied: stored?.satisfied ?? 0,
        total: total,
      ),
    );
  }
  return episodes;
}
