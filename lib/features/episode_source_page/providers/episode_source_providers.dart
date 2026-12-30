import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:novel_viewer/features/episode_cache/domain/episode_cache.dart';
import 'package:novel_viewer/features/episode_source_page/data/episode_record_reader.dart';
import 'package:novel_viewer/features/episode_source_page/domain/episode_source.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/shared/episode/episode_resolver.dart';
import 'package:path/path.dart' as p;

final _log = Logger('episode_source_page');

/// The page of the work the open episode belongs to, or null when there is no
/// source page to offer.
///
/// Decides whether the action is available and which site it names. It reads
/// no database, so turning episodes costs nothing.
final episodeSourceWorkUriProvider = Provider<Uri?>((ref) {
  final folder = ref.watch(readingNovelFolderProvider);
  if (folder == null) return null;
  final folderName = p.basename(folder);
  final novel = (ref.watch(allNovelsProvider).value ?? const [])
      .where((novel) => novel.folderName == folderName)
      .firstOrNull;
  return novel == null ? null : episodeSourceWorkUri(novel);
});

/// The page of the work to offer past the end of the open episode, or null
/// when the episode is not the last one, or has no source page.
///
/// Not "there is no next episode": that is also the answer while the listing
/// is still loading, or when the open file is not in it.
final episodeEndSourceProvider = Provider<Uri?>((ref) {
  final file = ref.watch(selectedFileProvider);
  final last = ref.watch(readingEpisodesProvider).value?.lastOrNull;
  if (file == null || last?.path != file.path) return null;
  return ref.watch(episodeSourceWorkUriProvider);
});

/// Finds the page of the open episode, or null when there is none to offer.
/// Called when the reader asks for the page, not before.
final resolveEpisodeSourceProvider = Provider<Future<Uri?> Function()>(
  (ref) => () async {
    final file = ref.read(selectedFileProvider);
    final folder = ref.read(readingNovelFolderProvider);
    final workUri = ref.read(episodeSourceWorkUriProvider);
    if (file == null || folder == null || workUri == null) return null;

    final number = extractNumericPrefix(file.name);
    if (number == null) return workUri;

    var episodes = const <EpisodeCache>[];
    try {
      episodes = await readEpisodeRecords(folder, number);
    } catch (e, stack) {
      _log.warning('Failed to read the episode records', e, stack);
    }
    return resolveEpisodeSourceUri(
      fileName: file.name,
      episodes: episodes,
      workUri: workUri,
    );
  },
);
