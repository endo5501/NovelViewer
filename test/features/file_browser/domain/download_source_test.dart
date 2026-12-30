import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/file_browser/domain/download_source.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';

NovelMetadata _novel(String siteType, String url) => NovelMetadata(
  siteType: siteType,
  novelId: 'id',
  title: 'title',
  url: url,
  folderName: '${siteType}_id',
  episodeCount: 1,
  downloadedAt: DateTime(2024, 1, 1),
);

void main() {
  group('downloadSourceUri', () {
    for (final (site, url) in [
      ('narou', 'https://ncode.syosetu.com/n1234ab/'),
      ('narou', 'https://novel18.syosetu.com/n1234ab/'),
      ('kakuyomu', 'https://kakuyomu.jp/works/1177354054880000000'),
      ('hameln', 'https://syosetu.org/novel/12345/'),
      ('aozora', 'https://www.aozora.gr.jp/cards/000148/files/789_14547.html'),
      ('narou', 'http://ncode.syosetu.com/n1234ab/'),
    ]) {
      test('$url は保存されているまま返る', () {
        expect(downloadSourceUri(_novel(site, url))?.toString(), url);
      });
    }

    for (final (reason, site, url) in [
      ('記事のあるコレクション', 'web', 'https://example.com/article'),
      ('空のコレクション', 'web', ''),
      ('空の URL', 'narou', ''),
      ('URL として解釈できない文字列', 'narou', 'https://[bad'),
      ('スキームの無い文字列', 'narou', 'ncode.syosetu.com/n1234ab/'),
      ('http / https 以外のスキーム', 'narou', 'file://host/etc/passwd'),
      ('ホストの無い URL', 'narou', 'https:///n1234ab/'),
    ]) {
      test('$reasonでは null になる', () {
        expect(downloadSourceUri(_novel(site, url)), isNull);
      });
    }
  });
}
