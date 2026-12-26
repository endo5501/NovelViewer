import 'package:path/path.dart' as p;

import '../../file_browser/data/file_system_service.dart';
import '../../tts/data/episode_audio_judge.dart';
import '../../tts/data/text_segmenter.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../domain/bulk_episode.dart';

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
  final judged = await judgeEpisodeAudio(
    path: path,
    coverage: coverage,
    repository: repository,
    segmenter: segmenter,
  );
  if (judged == null) return null;
  return BulkEpisode(
    fileName: p.basename(path),
    path: path,
    state: judged.state,
    satisfied: judged.satisfied,
    total: judged.total,
  );
}
