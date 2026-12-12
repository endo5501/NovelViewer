import '../../progress_sync/data/drive_app_data_client.dart';

typedef ManifestKey = ({String novelId, int episode});
typedef AudioKey = ({String novelId, int episode, String hash});

/// How the TTS audio transfer names and finds its files in appDataFolder
/// (design D1 / D2). Every file is found by exact appProperties matches,
/// never by name: Drive's `name contains` matches word prefixes, so a name
/// query cannot tell episode 1 from 12. A listing is still checked against
/// the parsed name before anything is used or deleted.
abstract final class TtsDriveNames {
  static const kindKey = 'ttsKind';
  static const novelKey = 'ttsNovel';
  static const episodeKey = 'ttsEpisode';
  static const _manifestKind = 'manifest';
  static const _audioKind = 'audio';

  static final _manifestName = RegExp(r'^tts-manifest-(.+)-(\d+)\.json$');
  static final _audioName = RegExp(
    r'^tts-audio-(.+)-(\d+)-([0-9a-f]{64})\.mp3$',
  );

  static String manifest(String novelId, int episode) =>
      'tts-manifest-$novelId-$episode.json';

  static String audio(String novelId, int episode, String hash) =>
      'tts-audio-$novelId-$episode-$hash.mp3';

  static ManifestKey? parseManifest(String name) {
    final match = _manifestName.firstMatch(name);
    if (match == null) return null;
    return (novelId: match.group(1)!, episode: int.parse(match.group(2)!));
  }

  static AudioKey? parseAudio(String name) {
    final match = _audioName.firstMatch(name);
    if (match == null) return null;
    return (
      novelId: match.group(1)!,
      episode: int.parse(match.group(2)!),
      hash: match.group(3)!,
    );
  }

  static Map<String, String> manifestProperties(String novelId, int episode) =>
      _properties(_manifestKind, novelId, episode);

  static Map<String, String> audioProperties(String novelId, int episode) =>
      _properties(_audioKind, novelId, episode);

  static Map<String, String> _properties(
    String kind,
    String novelId,
    int episode,
  ) => {kindKey: kind, novelKey: novelId, episodeKey: '$episode'};

  static String allManifestsQuery() => _has(kindKey, _manifestKind);

  static String novelManifestsQuery(String novelId) =>
      '${_has(kindKey, _manifestKind)} and ${_has(novelKey, novelId)}';

  static String episodeManifestQuery(String novelId, int episode) =>
      '${novelManifestsQuery(novelId)} and ${_has(episodeKey, '$episode')}';

  static String novelAudioQuery(String novelId) =>
      '${_has(kindKey, _audioKind)} and ${_has(novelKey, novelId)}';

  static String episodeAudioQuery(String novelId, int episode) =>
      '${novelAudioQuery(novelId)} and ${_has(episodeKey, '$episode')}';

  static String _has(String key, String value) =>
      "appProperties has { key='$key' and value='${_escape(value)}' }";

  static String _escape(String value) =>
      value.replaceAll(r'\', r'\\').replaceAll("'", r"\'");

  /// The manifests in [files] that belong to [novelId].
  static Iterable<DriveFile> manifestsOf(
    Iterable<DriveFile> files,
    String novelId,
  ) => files.where((f) => parseManifest(f.name)?.novelId == novelId);

  /// The segment MP3s in [files] that belong to [novelId].
  static Iterable<DriveFile> audioOfNovel(
    Iterable<DriveFile> files,
    String novelId,
  ) => files.where((f) => parseAudio(f.name)?.novelId == novelId);

  /// The segment MP3s in [files] that belong to [episode] of [novelId].
  static Iterable<DriveFile> audioOf(
    Iterable<DriveFile> files,
    String novelId,
    int episode,
  ) => files.where((f) {
    final key = parseAudio(f.name);
    return key != null && key.novelId == novelId && key.episode == episode;
  });
}
