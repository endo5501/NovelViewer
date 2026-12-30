import 'package:novel_viewer/features/episode_cache/domain/episode_cache.dart';
import 'package:novel_viewer/features/file_browser/domain/download_source.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/shared/episode/episode_resolver.dart';
import 'package:novel_viewer/shared/utils/file_name_utils.dart';

/// The sites where a reader can leave the author something on the page: a
/// cheer, a rating, a comment.
const _sitesWithReaderActions = {'kakuyomu', 'narou', 'hameln'};

/// The page of [novel] as a whole, or null when its site is not one of those
/// this feature is for, or it has no page to open.
Uri? episodeSourceWorkUri(NovelMetadata novel) =>
    _sitesWithReaderActions.contains(novel.siteType)
    ? downloadSourceUri(novel)
    : null;

/// The page of the episode stored as [fileName], or [workUri] when it cannot
/// be told for certain.
///
/// The number alone does not identify an episode. When the site inserts or
/// removes one the numbers shift, and records of episodes that are gone stay
/// behind, so the title has to agree as well and only one record may match.
/// Opening the work is better than opening someone's wrong chapter.
Uri resolveEpisodeSourceUri({
  required String fileName,
  required Iterable<EpisodeCache> episodes,
  required Uri workUri,
}) {
  final number = extractNumericPrefix(fileName);
  final title = RegExp(r'^\d+_(.*)\.txt$').firstMatch(fileName)?.group(1);
  if (number == null || title == null) return workUri;

  final matches = [
    for (final episode in episodes)
      if (episode.episodeIndex == number && safeName(episode.title) == title)
        episode,
  ];
  if (matches.length != 1) return workUri;

  final uri = Uri.tryParse(matches.single.url);
  if (uri == null || uri.host != workUri.host) return workUri;
  if (!uri.isScheme('https') && !uri.isScheme('http')) return workUri;
  return uri;
}
