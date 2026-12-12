import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/text_viewer/data/text_file_reader.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/local_episode_index.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory folder;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('local_episode_index_test_');
  });

  tearDown(() => folder.deleteSync(recursive: true));

  void write(String name, String text) =>
      File(p.join(folder.path, name)).writeAsStringSync(text);

  test('files are keyed by episode number, whatever their padding', () {
    write('005_第五話.txt', 'five');
    write('12_十二話.txt', 'twelve');
    write('notes.md', 'not an episode');

    final index = LocalEpisodeIndex.scan(folder.path);

    expect(index.episodes, {5, 12});
    expect(index.fileOf(5)!.fileName, '005_第五話.txt');
    expect(index.fileOf(12)!.fileName, '12_十二話.txt');
    expect(index.fileOf(7), isNull);
  });

  test('a file is found by name', () {
    write('05_第五話.txt', 'five');

    final index = LocalEpisodeIndex.scan(folder.path);

    expect(index.episodeOf('05_第五話.txt'), 5);
    expect(index.episodeOf('missing.txt'), isNull);
  });

  test('files without a prefix take their rank, as elsewhere', () {
    write('a.txt', 'a');
    write('b.txt', 'b');

    final index = LocalEpisodeIndex.scan(folder.path);

    expect(index.episodeOf('a.txt'), 1);
    expect(index.episodeOf('b.txt'), 2);
  });

  test(
    'the text hash is the one playback compares stored audio with',
    () async {
      // The streaming controller hashes TextFileReader.readFile of the episode;
      // any other reading would make every read-out episode look changed.
      write('005_第五話.txt', '本文\r\n二行目\n');
      final path = p.join(folder.path, '005_第五話.txt');

      final hash = await LocalEpisodeIndex.scan(folder.path).textHashOf(5);

      expect(hash, computeContentHash(await TextFileReader().readFile(path)));
    },
  );

  test('an episode not downloaded has no text hash', () async {
    expect(await LocalEpisodeIndex.scan(folder.path).textHashOf(3), isNull);
  });
}
