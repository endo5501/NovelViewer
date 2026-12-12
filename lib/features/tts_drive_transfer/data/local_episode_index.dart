import 'package:path/path.dart' as p;

import '../../../shared/episode/episode_resolver.dart';
import '../../../shared/utils/content_hash.dart';
import '../../text_viewer/data/text_file_reader.dart';

class LocalEpisodeFile {
  final int episode;
  final String fileName;
  final String path;

  const LocalEpisodeFile({
    required this.episode,
    required this.fileName,
    required this.path,
  });
}

/// A novel folder's episode files by episode number, which is what matches
/// an episode across devices: the zero-padding of a file name follows the
/// episode count at download time and so differs between them.
class LocalEpisodeIndex {
  LocalEpisodeIndex._(this._byEpisode, this._byName, this._reader);

  /// Lists the `.txt` files in [folderPath]. When two files share an episode
  /// number, the first by name wins.
  factory LocalEpisodeIndex.scan(String folderPath, {TextFileReader? reader}) {
    final names = listSortedTextFileNames(folderPath);
    final byEpisode = <int, LocalEpisodeFile>{};
    final byName = <String, int>{};
    for (final name in names) {
      final episode = effectiveEpisodeOrNull(name, names);
      if (episode == null) continue;
      byName[name] = episode;
      byEpisode.putIfAbsent(
        episode,
        () => LocalEpisodeFile(
          episode: episode,
          fileName: name,
          path: p.join(folderPath, name),
        ),
      );
    }
    return LocalEpisodeIndex._(byEpisode, byName, reader ?? TextFileReader());
  }

  final Map<int, LocalEpisodeFile> _byEpisode;
  final Map<String, int> _byName;
  final TextFileReader _reader;

  Set<int> get episodes => _byEpisode.keys.toSet();

  LocalEpisodeFile? fileOf(int episode) => _byEpisode[episode];

  int? episodeOf(String fileName) => _byName[fileName];

  /// The hash of the episode's text as playback computes it before reusing
  /// stored audio (`TextFileReader.readFile`, then `computeContentHash`), or
  /// null when the episode is not downloaded here.
  Future<String?> textHashOf(int episode) async {
    final file = _byEpisode[episode];
    if (file == null) return null;
    return computeContentHash(await _reader.readFile(file.path));
  }
}
