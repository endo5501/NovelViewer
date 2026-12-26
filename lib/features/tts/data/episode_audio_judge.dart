import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../../shared/utils/content_hash.dart';
import '../../text_viewer/data/text_file_reader.dart';
import '../domain/episode_audio_state.dart';
import 'text_segmenter.dart';
import 'tts_audio_repository.dart';

final _log = Logger('tts.judge');

/// An episode's audio, judged against [text], the file's content now.
class JudgedEpisode {
  const JudgedEpisode({
    required this.text,
    required this.state,
    required this.satisfied,
    required this.total,
  });

  final String text;
  final EpisodeAudioState state;

  /// Sentences with audio, or skipped.
  final int satisfied;
  final int total;
}

/// Judges the audio of the episode file at [path] from [coverage], or answers
/// null when the file cannot be read.
///
/// The one place that decides whether an episode's audio is complete: the
/// bulk generation screen shows its answer and continuous playback goes by it.
Future<JudgedEpisode?> judgeEpisodeAudio({
  required String path,
  required Map<String, StoredCoverage> coverage,
  required TtsAudioRepository repository,
  required TextSegmenter segmenter,
}) async {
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
    // Playback discards an episode without a hash, so one judged as finished
    // must be given it.
    final episode = await repository.findEpisodeByFileName(fileName);
    if (episode != null) {
      await repository.updateEpisodeTextHash(episode.id, textHash);
    }
  }
  final total = segmenter.splitIntoSentences(text).length;
  return JudgedEpisode(
    text: text,
    state: episodeAudioState(textHash: textHash, total: total, stored: stored),
    satisfied: stored?.satisfied ?? 0,
    total: total,
  );
}
