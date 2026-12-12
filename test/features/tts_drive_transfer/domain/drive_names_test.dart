import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/progress_sync/data/drive_app_data_client.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/drive_names.dart';

const _hash =
    '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

DriveFile _file(String name, [Map<String, String> props = const {}]) =>
    DriveFile(id: name, name: name, appProperties: props);

void main() {
  group('names', () {
    test('a manifest is named by novel and episode', () {
      expect(
        TtsDriveNames.manifest('narou_n1234ab', 12),
        'tts-manifest-narou_n1234ab-12.json',
      );
    });

    test('a segment MP3 is named by novel, episode and hash', () {
      expect(
        TtsDriveNames.audio('narou_n1234ab', 12, _hash),
        'tts-audio-narou_n1234ab-12-$_hash.mp3',
      );
    });

    test('parsing a manifest name gives its novel and episode', () {
      expect(
        TtsDriveNames.parseManifest('tts-manifest-narou_n1234ab-12.json'),
        (novelId: 'narou_n1234ab', episode: 12),
      );
    });

    test('a novel id with hyphens parses back whole', () {
      final name = TtsDriveNames.manifest('web-like-id-3', 7);

      expect(TtsDriveNames.parseManifest(name), (
        novelId: 'web-like-id-3',
        episode: 7,
      ));
      expect(
        TtsDriveNames.parseAudio(
          TtsDriveNames.audio('web-like-id-3', 7, _hash),
        ),
        (novelId: 'web-like-id-3', episode: 7, hash: _hash),
      );
    });

    test('names of other files parse to null', () {
      expect(TtsDriveNames.parseManifest('device-abc.json'), isNull);
      expect(TtsDriveNames.parseManifest('tts-manifest-x.json'), isNull);
      expect(TtsDriveNames.parseAudio('tts-audio-x-1-nothex.mp3'), isNull);
    });
  });

  group('properties', () {
    test('a manifest carries its kind, novel and episode', () {
      expect(TtsDriveNames.manifestProperties('narou_a', 12), {
        'ttsKind': 'manifest',
        'ttsNovel': 'narou_a',
        'ttsEpisode': '12',
      });
    });

    test('a segment MP3 carries its kind, novel and episode', () {
      expect(TtsDriveNames.audioProperties('narou_a', 12), {
        'ttsKind': 'audio',
        'ttsNovel': 'narou_a',
        'ttsEpisode': '12',
      });
    });
  });

  group('queries', () {
    test('all manifests match on the kind property exactly', () {
      expect(
        TtsDriveNames.allManifestsQuery(),
        "appProperties has { key='ttsKind' and value='manifest' }",
      );
    });

    test('one novel adds its id', () {
      expect(
        TtsDriveNames.novelManifestsQuery('narou_a'),
        "appProperties has { key='ttsKind' and value='manifest' } and "
        "appProperties has { key='ttsNovel' and value='narou_a' }",
      );
      expect(
        TtsDriveNames.novelAudioQuery('narou_a'),
        "appProperties has { key='ttsKind' and value='audio' } and "
        "appProperties has { key='ttsNovel' and value='narou_a' }",
      );
    });

    test('one episode adds its number', () {
      expect(
        TtsDriveNames.episodeAudioQuery('narou_a', 12),
        "appProperties has { key='ttsKind' and value='audio' } and "
        "appProperties has { key='ttsNovel' and value='narou_a' } and "
        "appProperties has { key='ttsEpisode' and value='12' }",
      );
      expect(
        TtsDriveNames.episodeManifestQuery('narou_a', 12),
        "appProperties has { key='ttsKind' and value='manifest' } and "
        "appProperties has { key='ttsNovel' and value='narou_a' } and "
        "appProperties has { key='ttsEpisode' and value='12' }",
      );
    });

    test('quotes and backslashes in a value are escaped', () {
      expect(
        TtsDriveNames.novelAudioQuery(r"a'b\c"),
        contains(r"value='a\'b\\c'"),
      );
    });
  });

  group('checking what a listing returned', () {
    test('keeps only the episode asked for, not one sharing its digits', () {
      final files = [
        _file(TtsDriveNames.audio('narou_a', 1, _hash)),
        _file(TtsDriveNames.audio('narou_a', 12, _hash)),
      ];

      expect(
        [for (final f in TtsDriveNames.audioOf(files, 'narou_a', 1)) f.name],
        [TtsDriveNames.audio('narou_a', 1, _hash)],
      );
    });

    test('keeps only the novel asked for, not one its id is a prefix of', () {
      final files = [
        _file(TtsDriveNames.manifest('narou_a', 1)),
        _file(TtsDriveNames.manifest('narou_ab', 1)),
      ];

      expect(
        [for (final f in TtsDriveNames.manifestsOf(files, 'narou_a')) f.name],
        [TtsDriveNames.manifest('narou_a', 1)],
      );
      expect(
        [
          for (final f in TtsDriveNames.audioOfNovel([
            _file(TtsDriveNames.audio('narou_a', 1, _hash)),
            _file(TtsDriveNames.audio('narou_ab', 1, _hash)),
          ], 'narou_a'))
            f.name,
        ],
        [TtsDriveNames.audio('narou_a', 1, _hash)],
      );
    });
  });
}
