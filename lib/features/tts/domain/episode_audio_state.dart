/// How much of an episode's read-aloud audio exists.
enum EpisodeAudioState {
  none,
  partial,
  completed,

  /// The text was revised after its audio was made, so that audio no longer
  /// belongs to it: the episode can only be rebuilt.
  textDiffers,
}

/// What is stored of an episode: the hash of the text it was made from (null
/// for one stored before hashes were), and how many sentences have audio or
/// are skipped.
typedef StoredCoverage = ({String? textHash, int satisfied});

/// Judged from the stored sentences rather than the stored status, which
/// older versions left at "partial" for finished episodes.
EpisodeAudioState episodeAudioState({
  required String textHash,
  required int total,
  required StoredCoverage? stored,
}) {
  final storedHash = stored?.textHash;
  if (storedHash != null && storedHash != textHash) {
    return EpisodeAudioState.textDiffers;
  }
  final satisfied = stored?.satisfied ?? 0;
  if (satisfied >= total) return EpisodeAudioState.completed;
  return satisfied == 0 ? EpisodeAudioState.none : EpisodeAudioState.partial;
}
