import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_library.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/drive_names.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/tts_drive_manifest.dart';

import '../fakes.dart';

const _h1 = '1111111111111111111111111111111111111111111111111111111111111111';
const _h2 = '2222222222222222222222222222222222222222222222222222222222222222';

/// Puts a version of [episode] of [novelId] on [drive], with one MP3 per
/// hash and [bytes] of audio in all.
Future<void> _put(
  FakeDrive drive,
  String novelId,
  int episode, {
  List<String> hashes = const [_h1],
  int bytes = 100,
  String? title,
  DateTime? writtenAt,
}) async {
  final manifest = TtsDriveManifest(
    versionId: '$novelId-$episode',
    novelId: novelId,
    episode: episode,
    title: title,
    textHash: 't',
    status: 'completed',
    sampleRate: 24000,
    bitrateKbps: 64,
    writtenBy: 'Mac',
    writtenAt: writtenAt ?? DateTime.utc(2026, 12, episode),
    segments: [
      for (var i = 0; i < hashes.length; i++)
        TtsDriveManifestSegment(
          index: i,
          text: '文',
          textOffset: i,
          textLength: 1,
          skip: false,
          memo: null,
          refWav: null,
          audio: hashes[i],
          sampleCount: 1,
          encoderDelay: 0,
          bytes: bytes ~/ hashes.length,
        ),
    ],
  );
  for (final hash in hashes) {
    await drive.create(
      TtsDriveNames.audio(novelId, episode, hash),
      Uint8List(bytes ~/ hashes.length),
      mimeType: 'audio/mpeg',
      appProperties: TtsDriveNames.audioProperties(novelId, episode),
    );
  }
  await drive.create(
    TtsDriveNames.manifest(novelId, episode),
    Uint8List.fromList(utf8.encode(manifest.encode())),
    mimeType: 'application/json',
    appProperties: manifest.appProperties(),
  );
}

void main() {
  late FakeDrive drive;
  late TtsDriveLibrary library;

  setUp(() {
    drive = FakeDrive();
    library = TtsDriveLibrary(drive);
  });

  group('delete (5.6)', () {
    test('chosen episodes go with their MP3s; others stay', () async {
      await _put(drive, 'narou_a', 1, hashes: [_h1, _h2]);
      await _put(drive, 'narou_a', 12);

      await library.deleteEpisodes('narou_a', [1]);

      expect(drive.namesWhere((n) => true), [
        TtsDriveNames.audio('narou_a', 12, _h1),
        TtsDriveNames.manifest('narou_a', 12),
      ]);
    });

    test(
      'a whole novel goes; another novel with the same audio stays',
      () async {
        await _put(drive, 'narou_a', 1);
        await _put(drive, 'narou_a', 2);
        await _put(drive, 'narou_ab', 1);

        await library.deleteNovel('narou_a');

        expect(drive.namesWhere((n) => true), [
          TtsDriveNames.audio('narou_ab', 1, _h1),
          TtsDriveNames.manifest('narou_ab', 1),
        ]);
      },
    );

    test('progress sync files are never touched', () async {
      await drive.create(
        'device-abc.json',
        Uint8List(1),
        mimeType: 'application/json',
      );
      await _put(drive, 'narou_a', 1);

      await library.deleteNovel('narou_a');

      expect(drive.namesWhere((n) => true), ['device-abc.json']);
    });
  });

  group('overview (5.7)', () {
    test(
      'novels on Drive with their episodes and bytes, and the total',
      () async {
        await _put(drive, 'narou_a', 1, bytes: 100, title: '小説A');
        await _put(drive, 'narou_a', 2, bytes: 50, title: '小説A');
        await _put(drive, 'kakuyomu_b', 7, bytes: 30, title: '小説B');

        final overview = await library.overview();

        expect(overview.totalBytes, 180);
        expect(
          [for (final n in overview.novels) n.novelId],
          ['kakuyomu_b', 'narou_a'],
        );
        final a = overview.novels.firstWhere((n) => n.novelId == 'narou_a');
        expect(a.episodeCount, 2);
        expect(a.totalBytes, 150);
        expect(a.title, '小説A');
        expect(a.lastWrittenAt, DateTime.utc(2026, 12, 2));
      },
    );

    test('a duplicate manifest of an episode counts once', () async {
      await _put(drive, 'narou_a', 1, bytes: 100);
      final manifest = drive.files.values.firstWhere(
        (f) => f.name == TtsDriveNames.manifest('narou_a', 1),
      );
      drive.files['dup'] = manifest;

      final overview = await library.overview();

      expect(overview.novels.single.episodeCount, 1);
      expect(overview.totalBytes, 100);
    });

    test('nothing on Drive is an empty overview', () async {
      final overview = await library.overview();

      expect(overview.novels, isEmpty);
      expect(overview.totalBytes, 0);
    });
  });
}
