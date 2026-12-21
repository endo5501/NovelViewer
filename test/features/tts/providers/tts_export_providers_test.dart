import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/providers/tts_export_providers.dart';
import 'package:novel_viewer/features/tts/domain/tts_segment.dart';
import 'package:novel_viewer/features/tts/domain/tts_segment_summary.dart';
import 'package:path/path.dart' as p;

import '../../../test_utils/fake_file_picker_platform.dart';

TtsSegment _segment({
  required int index,
  Uint8List? audioData,
  bool skip = false,
}) => TtsSegment(
  id: index + 1,
  episodeId: 1,
  segmentIndex: index,
  text: '文$index。',
  textOffset: index * 4,
  textLength: 3,
  audioData: audioData,
  sampleCount: audioData == null ? null : 5,
  refWavPath: null,
  memo: null,
  skip: skip,
  createdAt: DateTime.utc(2026, 1, 1),
);

Uint8List _wav(int marker) => Uint8List.fromList([marker, marker, marker]);

void main() {
  group('exportableWavSegments', () {
    test('collects audio in segment order', () {
      final result = exportableWavSegments([
        _segment(index: 0, audioData: _wav(1)),
        _segment(index: 1, audioData: _wav(2)),
        _segment(index: 2, audioData: _wav(3)),
      ]);

      expect(result.map((w) => w.first), [1, 2, 3]);
    });

    test('omits segments without audio', () {
      final result = exportableWavSegments([
        _segment(index: 0, audioData: _wav(1)),
        _segment(index: 1),
        _segment(index: 2, audioData: _wav(3)),
      ]);

      expect(result.map((w) => w.first), [1, 3]);
    });

    test('omits skipped segments even when they hold audio', () {
      final result = exportableWavSegments([
        _segment(index: 0, audioData: _wav(1)),
        _segment(index: 1, audioData: _wav(2), skip: true),
        _segment(index: 2, audioData: _wav(3)),
      ]);

      // Skipping keeps the recording, so filtering on audio alone would
      // silently splice a sentence the user excluded back into the MP3.
      expect(result.map((w) => w.first), [1, 3]);
    });

    test('returns empty when every segment holding audio is skipped', () {
      final result = exportableWavSegments([
        _segment(index: 0, audioData: _wav(1), skip: true),
        _segment(index: 1, audioData: _wav(2), skip: true),
      ]);

      expect(result, isEmpty);
    });

    test('returns empty for an episode with no segments', () {
      expect(exportableWavSegments([]), isEmpty);
    });
  });

  group('exportEpisodeToMp3', () {
    late Directory tempDir;
    late ProviderContainer container;
    late _FakeRepository repository;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('tts_export_test');
      container = ProviderContainer();
    });

    tearDown(() {
      container.dispose();
      tempDir.deleteSync(recursive: true);
    });

    Future<bool> export(
      List<TtsSegment> segments, {
      required Mp3Exporter exporter,
    }) => exportEpisodeToMp3(
      stateNotifier: container.read(ttsExportStateProvider.notifier),
      progressNotifier: container.read(ttsExportProgressProvider.notifier),
      repository: repository = _FakeRepository(segments),
      episodeId: 1,
      episodeFileName: '0001_第1.5話.txt',
      sampleRate: 24000,
      exporter: exporter,
    );

    final withAudio = [_segment(index: 0, audioData: _wav(1))];

    test(
      'writes to the path chosen in the dialog, which offers mp3 only',
      () async {
        final path = p.join(tempDir.path, '第1話 前編.mp3');
        final picker = FakeFilePickerPlatform(savePath: path)..install();

        final exported = await export(
          withAudio,
          exporter: _writing(utf8.encode('mp3')),
        );

        expect(exported, isTrue);
        expect(File(path).readAsStringSync(), 'mp3');
        expect(picker.offeredFileName, '0001_第1.5話.mp3');
        expect(picker.darwinSaveExtensions, ['mp3']);
        expect(picker.windowsSaveExtensions, ['mp3']);
      },
    );

    test('a cancelled dialog exports nothing', () async {
      FakeFilePickerPlatform().install();
      var exports = 0;

      final exported = await export(
        withAudio,
        exporter: _writing(const [], onCall: () => exports++),
      );

      expect(exported, isFalse);
      expect(exports, 0);
      // An episode's WAVs are large; they are read only once they are wanted.
      expect(repository.audioLoads, 0);
    });

    test('without audio it fails before the dialog can empty a file', () async {
      final path = p.join(tempDir.path, 'kept.mp3');
      File(path).writeAsStringSync('earlier export');
      final picker = FakeFilePickerPlatform(savePath: path)..install();

      await expectLater(
        export([
          _segment(index: 0),
          _segment(index: 1, audioData: _wav(1), skip: true),
        ], exporter: _writing(const [])),
        throwsException,
      );

      expect(picker.saveDialogs, 0);
      expect(File(path).readAsStringSync(), 'earlier export');
    });

    test(
      'audio deleted while the dialog is open fails without a file',
      () async {
        final path = p.join(tempDir.path, 'gone.mp3');
        FakeFilePickerPlatform(
          savePath: path,
          onSave: () => repository.deleteAudio(),
        ).install();
        var exports = 0;

        await expectLater(
          export(
            withAudio,
            exporter: _writing(const [], onCall: () => exports++),
          ),
          throwsException,
        );

        expect(exports, 0);
        expect(File(path).existsSync(), isFalse);
      },
    );

    test('a failed export leaves no empty file and returns to idle', () async {
      final path = p.join(tempDir.path, 'failed.mp3');
      FakeFilePickerPlatform(savePath: path).install();

      await expectLater(
        export(withAudio, exporter: _failing),
        throwsA(isA<StateError>()),
      );

      expect(File(path).existsSync(), isFalse);
      expect(container.read(ttsExportStateProvider), TtsExportState.idle);
    });
  });
}

Mp3Exporter _writing(List<int> bytes, {void Function()? onCall}) =>
    ({
      required wavSegments,
      required outputPath,
      required sampleRate,
      required bitrate,
      required onProgress,
    }) async {
      onCall?.call();
      await File(outputPath).writeAsBytes(bytes);
    };

Future<void> _failing({
  required List<Uint8List> wavSegments,
  required String outputPath,
  required int sampleRate,
  required int bitrate,
  required void Function(int current, int total) onProgress,
}) async => throw StateError('encoder failed');

class _FakeRepository extends Fake implements TtsAudioRepository {
  _FakeRepository(this._segments);

  List<TtsSegment> _segments;

  void deleteAudio() => _segments = [];

  int audioLoads = 0;

  @override
  Future<List<TtsSegment>> getSegments(int episodeId) async {
    audioLoads++;
    return _segments;
  }

  @override
  Future<List<TtsSegmentSummary>> getSegmentSummaries(int episodeId) async => [
    for (final s in _segments)
      TtsSegmentSummary(
        segmentIndex: s.segmentIndex,
        text: s.text,
        textOffset: s.textOffset,
        textLength: s.textLength,
        skip: s.skip,
        memo: s.memo,
        refWavPath: s.refWavPath,
        sampleCount: s.sampleCount,
        hasAudio: s.audioData != null,
      ),
  ];
}
