import '../../tts/domain/episode_audio_state.dart';

export '../../tts/domain/episode_audio_state.dart' show StoredCoverage;

/// How much of an episode's audio exists, as playback judges it too.
typedef BulkEpisodeState = EpisodeAudioState;

const bulkEpisodeState = episodeAudioState;

/// One episode file of a novel, as the bulk generation screen lists it.
class BulkEpisode {
  const BulkEpisode({
    required this.fileName,
    required this.path,
    required this.state,
    required this.satisfied,
    required this.total,
  });

  final String fileName;
  final String path;
  final BulkEpisodeState state;

  /// Sentences with audio, or skipped.
  final int satisfied;
  final int total;

  bool get selectable => state != BulkEpisodeState.completed;

  /// Whether the range selections take it. A revised episode is left to the
  /// reader's own choice, since rebuilding it discards what is stored.
  bool get isPending =>
      state == BulkEpisodeState.none || state == BulkEpisodeState.partial;
}

/// The pending ones among the [count] episodes from [current] on, or from the
/// first when [current] is null or not in the list.
Set<String> selectFromCurrent(
  List<BulkEpisode> episodes, {
  required String? current,
  required int count,
}) {
  final index = episodes.indexWhere((e) => e.fileName == current);
  return selectAllPending(
    episodes.skip(index < 0 ? 0 : index).take(count).toList(),
  );
}

Set<String> selectAllPending(List<BulkEpisode> episodes) => {
  for (final e in episodes)
    if (e.isPending) e.fileName,
};
