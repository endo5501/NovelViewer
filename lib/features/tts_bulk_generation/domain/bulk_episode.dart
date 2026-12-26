/// How much of an episode's read-aloud audio exists.
enum BulkEpisodeState {
  none,
  partial,
  completed,

  /// The text was revised after its audio was made, so that audio cannot be
  /// continued: the episode is only rebuilt, once the reader agrees.
  textDiffers,
}

/// What is stored of an episode: the hash of the text it was made from (null
/// for one stored before hashes were), and how many sentences have audio or
/// are skipped.
typedef StoredCoverage = ({String? textHash, int satisfied});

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

/// Judged from the stored sentences rather than the stored status, which
/// older versions left at "partial" for finished episodes.
BulkEpisodeState bulkEpisodeState({
  required String textHash,
  required int total,
  required StoredCoverage? stored,
}) {
  final storedHash = stored?.textHash;
  if (storedHash != null && storedHash != textHash) {
    return BulkEpisodeState.textDiffers;
  }
  final satisfied = stored?.satisfied ?? 0;
  if (satisfied >= total) return BulkEpisodeState.completed;
  return satisfied == 0 ? BulkEpisodeState.none : BulkEpisodeState.partial;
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
