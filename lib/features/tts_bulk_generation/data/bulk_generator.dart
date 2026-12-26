import '../domain/bulk_episode.dart';
import 'tts_multi_episode_runner.dart';

/// Why a run cannot start now.
enum BulkStartBlock {
  /// An episode is being read aloud, or generated for it.
  speaking,

  /// The engine's model is missing, or must be downloaded again.
  modelNotReady,
}

/// What the bulk generation screen needs of one novel.
abstract interface class BulkGenerator {
  Future<List<BulkEpisode>> loadEpisodes();

  /// The episode of [fileName] as [loadEpisodes] lists it, or null when it
  /// cannot be read.
  Future<BulkEpisode?> loadEpisode(String fileName);

  /// The file name of the episode being read, or read last, or null.
  Future<String?> currentEpisode();

  BulkStartBlock? get startBlock;

  Future<BulkOutcome> run(
    List<BulkTarget> targets, {
    required void Function(BulkProgress progress) onProgress,
    required void Function(String fileName) onEpisodeDone,
  });

  /// Ends the run, which then completes; does nothing without one.
  void cancel();
}
