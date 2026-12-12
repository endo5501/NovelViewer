import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/progress_sync/data/drive_app_data_client.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/drive_names.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/tts_drive_manifest.dart';

TtsDriveManifest _manifest({
  String? title = '転生したら',
  String writtenBy = 'iPad',
}) => TtsDriveManifest(
  versionId: '11111111-2222-3333-4444-555555555555',
  novelId: 'narou_n1234ab',
  episode: 12,
  title: title,
  textHash: 'a' * 64,
  status: 'completed',
  sampleRate: 48000,
  bitrateKbps: 64,
  writtenBy: writtenBy,
  writtenAt: DateTime.utc(2026, 12, 10, 9, 30),
  segments: const [
    TtsDriveManifestSegment(
      index: 0,
      text: '一文目。',
      textOffset: 0,
      textLength: 4,
      skip: false,
      memo: null,
      refWav: 'voice_a.wav',
      audio: 'b0',
      sampleCount: 48213,
      encoderDelay: 2257,
      bytes: 3904,
    ),
    TtsDriveManifestSegment(
      index: 1,
      text: '二文目。',
      textOffset: 4,
      textLength: 4,
      skip: true,
      memo: 'メモ',
      refWav: null,
      audio: null,
      sampleCount: null,
      encoderDelay: null,
      bytes: null,
    ),
  ],
);

int _utf8Length(String s) => utf8.encode(s).length;

void main() {
  group('JSON', () {
    test('round-trips', () {
      final manifest = _manifest();

      expect(TtsDriveManifest.decode(manifest.encode()), manifest);
    });

    test('carries the format version', () {
      final json = jsonDecode(_manifest().encode()) as Map<String, dynamic>;

      expect(json['formatVersion'], TtsDriveManifest.formatVersion);
    });

    test('a newer format is told apart from a broken file', () {
      final json = jsonDecode(_manifest().encode()) as Map<String, dynamic>;
      json['formatVersion'] = TtsDriveManifest.formatVersion + 1;

      expect(
        () => TtsDriveManifest.decode(jsonEncode(json)),
        throwsA(
          isA<UnsupportedManifestFormatException>().having(
            (e) => e.formatVersion,
            'formatVersion',
            TtsDriveManifest.formatVersion + 1,
          ),
        ),
      );
    });

    test('a broken file is a FormatException', () {
      expect(
        () => TtsDriveManifest.decode('{"formatVersion": 1}'),
        throwsFormatException,
      );
      expect(() => TtsDriveManifest.decode('not json'), throwsFormatException);
    });

    test('totals the MP3 bytes', () {
      expect(_manifest().totalBytes, 3904);
    });
  });

  group('appProperties', () {
    test('carry the search keys and the summary', () {
      final props = _manifest().appProperties();

      expect(props, containsPair('ttsKind', 'manifest'));
      expect(props, containsPair('ttsNovel', 'narou_n1234ab'));
      expect(props, containsPair('ttsEpisode', '12'));
      expect(props, containsPair('textHash', 'a' * 64));
      expect(props, containsPair('versionId', _manifest().versionId));
      expect(props, containsPair('writtenBy', 'iPad'));
      expect(props, containsPair('totalBytes', '3904'));
      expect(props, containsPair('segments', '2'));
      expect(props, containsPair('title', '転生したら'));
    });

    test('every property fits in 124 bytes of key and value', () {
      final props = _manifest(
        title: '長' * 200,
        writtenBy: 'iPad (とても長い名前のデバイス' * 10,
      ).appProperties();

      for (final MapEntry(:key, :value) in props.entries) {
        expect(
          _utf8Length(key) + _utf8Length(value),
          lessThanOrEqualTo(124),
          reason: key,
        );
      }
      expect(props['title'], startsWith('長長長'));
    });

    test('cutting a title never splits a character', () {
      final props = _manifest(title: '😀' * 100).appProperties();

      expect(
        props['title']!.runes.every((r) => r == '😀'.runes.single),
        isTrue,
      );
    });

    test('read back into a summary', () {
      final manifest = _manifest();
      final summary = TtsDriveManifestSummary.fromFile(
        DriveFile(
          id: 'f1',
          name: TtsDriveNames.manifest('narou_n1234ab', 12),
          size: 2000,
          appProperties: manifest.appProperties(),
        ),
      )!;

      expect(summary.fileId, 'f1');
      expect(summary.novelId, 'narou_n1234ab');
      expect(summary.episode, 12);
      expect(summary.textHash, 'a' * 64);
      expect(summary.versionId, manifest.versionId);
      expect(summary.writtenBy, 'iPad');
      expect(summary.writtenAt, manifest.writtenAt);
      expect(summary.totalBytes, 3904);
      expect(summary.segmentCount, 2);
      expect(summary.title, '転生したら');
      expect(summary.isReadable, isTrue);
    });

    test('a summary of a newer format is not readable', () {
      final props = _manifest().appProperties()
        ..['formatVersion'] = '${TtsDriveManifest.formatVersion + 1}';

      final summary = TtsDriveManifestSummary.fromFile(
        DriveFile(
          id: 'f1',
          name: TtsDriveNames.manifest('narou_n1234ab', 12),
          appProperties: props,
        ),
      )!;

      expect(summary.isReadable, isFalse);
    });

    test('a file without the summary gives no summary', () {
      expect(
        TtsDriveManifestSummary.fromFile(
          DriveFile(id: 'f1', name: TtsDriveNames.manifest('narou_a', 1)),
        ),
        isNull,
      );
    });
  });
}
