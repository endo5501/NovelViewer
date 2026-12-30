import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/episode_cache/domain/episode_cache.dart';
import 'package:novel_viewer/features/episode_source_page/domain/episode_source.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';

NovelMetadata _novel(String siteType, String url) => NovelMetadata(
  siteType: siteType,
  novelId: 'id',
  title: '作品',
  url: url,
  folderName: '${siteType}_id',
  episodeCount: 1,
  downloadedAt: DateTime(2026),
);

EpisodeCache _episode(int index, String title, String url) => EpisodeCache(
  url: url,
  episodeIndex: index,
  title: title,
  lastModified: null,
  downloadedAt: DateTime(2026),
);

void main() {
  group('episodeSourceWorkUri', () {
    for (final (site, url) in [
      ('kakuyomu', 'https://kakuyomu.jp/works/1'),
      ('narou', 'https://ncode.syosetu.com/n1234ab/'),
      ('narou', 'https://novel18.syosetu.com/n1234ab/'),
      ('hameln', 'https://syosetu.org/novel/1/'),
    ]) {
      test('$url is offered', () {
        expect(episodeSourceWorkUri(_novel(site, url)), Uri.parse(url));
      });
    }

    for (final (site, url) in [
      ('aozora', 'https://www.aozora.gr.jp/cards/1/files/1.html'),
      ('web', 'https://example.com/article'),
      ('kakuyomu', ''),
      ('kakuyomu', 'file:///etc/passwd'),
      ('kakuyomu', 'https:///works/1'),
    ]) {
      test('$site "$url" is not offered', () {
        expect(episodeSourceWorkUri(_novel(site, url)), isNull);
      });
    }
  });

  group('resolveEpisodeSourceUri', () {
    final work = Uri.parse('https://kakuyomu.jp/works/1');
    const base = 'https://kakuyomu.jp/works/1/episodes';

    Uri resolve(String fileName, List<EpisodeCache> episodes) =>
        resolveEpisodeSourceUri(
          fileName: fileName,
          episodes: episodes,
          workUri: work,
        );

    test('the episode with the same number and title is opened', () {
      expect(
        resolve('3_閑話.txt', [
          _episode(2, '閑話', '$base/2'),
          _episode(3, '閑話', '$base/3'),
        ]),
        Uri.parse('$base/3'),
      );
    });

    test('zero padding of the file name does not matter', () {
      expect(
        resolve('003_第三話.txt', [_episode(3, '第三話', '$base/3')]),
        Uri.parse('$base/3'),
      );
    });

    test('the title is compared as it is written into a file name', () {
      expect(
        resolve('1_何_ なぜ_.txt', [_episode(1, '何?  なぜ? ', '$base/1')]),
        Uri.parse('$base/1'),
      );
    });

    test('a short story opens the work page', () {
      expect(resolve('1_作品.txt', [_episode(1, '作品', '$work')]), work);
    });

    test('another title under the same number falls back to the work', () {
      expect(resolve('3_第三話.txt', [_episode(3, '挿入話', '$base/9')]), work);
    });

    test('several matches fall back to the work', () {
      expect(
        resolve('3_閑話.txt', [
          _episode(3, '閑話', '$base/3'),
          _episode(3, '閑話', '$base/9'),
        ]),
        work,
      );
    });

    test('no records fall back to the work', () {
      expect(resolve('3_第三話.txt', const []), work);
    });

    test('a file without a number falls back to the work', () {
      expect(resolve('第三話.txt', [_episode(3, '第三話', '$base/3')]), work);
    });

    for (final url in [
      'https://evil.example/works/1/episodes/3',
      'file://kakuyomu.jp/works/1/episodes/3',
      '::not a url::',
    ]) {
      test('the stored URL "$url" is refused', () {
        expect(resolve('3_第三話.txt', [_episode(3, '第三話', url)]), work);
      });
    }
  });
}
