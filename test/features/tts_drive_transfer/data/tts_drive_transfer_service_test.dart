import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/lame_encoder_lock.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/local_episode_index.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/drive_names.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/episode_transfer_state.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/tts_drive_manifest.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../fakes.dart';

const _novel = 'narou_n1234ab';

/// One device: its own novel folder and tts_audio.db, sharing [drive].
class _Device {
  _Device(this.name, this.drive, {String padding = '0'}) {
    folder = Directory.systemTemp.createTempSync('tts_drive_${name}_');
    for (var ep = 1; ep <= 20; ep++) {
      final prefix = ep.toString().padLeft(padding.length + 1, '0');
      File(
        p.join(folder.path, '${prefix}_第$ep話.txt'),
      ).writeAsStringSync('第$ep話の本文');
    }
    database = TtsAudioDatabase(folder.path);
    repository = TtsAudioRepository(database);
  }

  final String name;
  final FakeDrive drive;
  final codec = FakeCodec();
  late final Directory folder;
  late final TtsAudioDatabase database;
  late final TtsAudioRepository repository;
  final activity = <String, LocalAudioActivity>{};
  final pulled = <String>[];
  final encoderLock = LameEncoderLock();
  var clock = DateTime.utc(2026, 12, 10, 9);
  var nextVersion = 0;

  TtsDriveTransferService service() => TtsDriveTransferService(
    drive: drive,
    codec: codec,
    repository: repository,
    index: LocalEpisodeIndex.scan(folder.path),
    novelId: _novel,
    title: '小説',
    deviceName: name,
    activityOf: (fileName) => activity[fileName] ?? LocalAudioActivity.idle,
    voiceExists: (voice) => voice == 'voice_a.wav',
    onEpisodePulled: pulled.add,
    encoderLock: encoderLock,
    now: () => clock,
    newVersionId: () => '$name-v${nextVersion++}',
  );

  String fileOf(int episode) =>
      LocalEpisodeIndex.scan(folder.path).fileOf(episode)!.fileName;

  /// Generates audio for [episode]: one segment per value, sample = value.
  Future<int> generate(
    int episode,
    List<int> values, {
    Set<int> skip = const {},
    String? refWav,
  }) async {
    final fileName = fileOf(episode);
    final text = File(p.join(folder.path, fileName)).readAsStringSync();
    final id = await repository.createEpisode(
      fileName: fileName,
      sampleRate: 24000,
      status: TtsEpisodeStatus.completed,
      textHash: computeContentHash(text),
    );
    for (var i = 0; i < values.length; i++) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: '文$i',
        textOffset: i,
        textLength: 1,
        audioData: wavOf(values[i]),
        sampleCount: 1,
        refWavPath: refWav,
        skip: skip.contains(i),
      );
    }
    return id;
  }

  Future<List<int?>> samples(int episode) async {
    final ep = await repository.findEpisodeByFileName(fileOf(episode));
    if (ep == null) return [];
    return [
      for (final s in await repository.getSegments(ep.id))
        s.audioData == null
            ? null
            : ByteData.sublistView(s.audioData!).getInt16(44, Endian.little),
    ];
  }

  /// The sample rate in the header of each segment's WAV.
  Future<List<int?>> rates(int episode) async {
    final ep = await repository.findEpisodeByFileName(fileOf(episode));
    if (ep == null) return [];
    return [
      for (final s in await repository.getSegments(ep.id))
        s.audioData == null
            ? null
            : ByteData.sublistView(s.audioData!).getUint32(24, Endian.little),
    ];
  }

  Future<EpisodeTransferState?> stateOf(int episode) async =>
      (await service().loadStatuses())[episode]?.status.state;

  Future<void> dispose() async {
    await database.close();
    folder.deleteSync(recursive: true);
  }
}

void main() {
  late FakeDrive drive;
  late _Device mac;
  late _Device ipad;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    drive = FakeDrive();
    mac = _Device('Mac', drive);
    ipad = _Device('iPad', drive, padding: '00');
  });

  tearDown(() async {
    await mac.dispose();
    await ipad.dispose();
  });

  List<String> audioOnDrive(int episode) =>
      drive.namesWhere((n) => TtsDriveNames.parseAudio(n)?.episode == episode);

  TtsDriveManifest manifestOnDrive(int episode) => TtsDriveManifest.decode(
    drive.manifestJson(TtsDriveNames.manifest(_novel, episode)),
  );

  group('write (5.1)', () {
    test('an episode only here goes up with every segment', () async {
      await mac.generate(12, [10, 11, 12]);

      await mac.service().push(12);

      expect(audioOnDrive(12), hasLength(3));
      final manifest = manifestOnDrive(12);
      expect(manifest.writtenBy, 'Mac');
      expect(manifest.writtenAt, mac.clock);
      expect(manifest.sampleRate, 24000);
      expect(manifest.status, 'completed');
      expect([for (final s in manifest.segments) s.text], ['文0', '文1', '文2']);
      expect(await mac.stateOf(12), EpisodeTransferState.same);
    });

    test('the manifest is written after every segment', () async {
      await mac.generate(12, [10, 11]);

      await mac.service().push(12);

      final creates = drive.log.where((l) => l.startsWith('create')).toList();
      expect(creates.last, 'create ${TtsDriveNames.manifest(_novel, 12)}');
    });

    test('only the segment made again is sent and encoded', () async {
      await mac.generate(12, [10, 11, 12]);
      await mac.service().push(12);
      await ipad.service().pull(12);
      final id = (await ipad.repository.findEpisodeByFileName(
        ipad.fileOf(12),
      ))!.id;
      await ipad.repository.updateSegmentAudio(id, 1, wavOf(99), 1);
      drive.log.clear();

      await ipad.service().push(12);

      expect(ipad.codec.encoded, [99]);
      expect(drive.log.where((l) => l.startsWith('create')).toList(), [
        startsWith('create tts-audio-'),
      ]);
      expect(manifestOnDrive(12).writtenBy, 'iPad');
    });

    test('a segment written unchanged keeps the MP3 first written', () async {
      await mac.generate(12, [10, 11, 12]);
      await mac.service().push(12);
      final first = manifestOnDrive(12).segments[0].audio;
      await ipad.service().pull(12);
      final id = (await ipad.repository.findEpisodeByFileName(
        ipad.fileOf(12),
      ))!.id;
      await ipad.repository.updateSegmentAudio(id, 1, wavOf(99), 1);

      await ipad.service().push(12);

      expect(manifestOnDrive(12).segments[0].audio, first);
    });

    test('an MP3 no version uses any more is deleted', () async {
      await mac.generate(12, [10, 11]);
      await mac.service().push(12);
      final id = (await mac.repository.findEpisodeByFileName(
        mac.fileOf(12),
      ))!.id;
      await mac.repository.updateSegmentAudio(id, 1, wavOf(77), 1);

      await mac.service().push(12);

      expect(audioOnDrive(12), hasLength(2));
      final hashes = {for (final s in manifestOnDrive(12).segments) s.audio};
      for (final name in audioOnDrive(12)) {
        expect(hashes, contains(TtsDriveNames.parseAudio(name)!.hash));
      }
    });

    test('a duplicate manifest left by a retried create is cleared', () async {
      await mac.generate(12, [10]);
      await mac.service().push(12);
      final original = drive.files.entries.firstWhere(
        (e) => e.value.name == TtsDriveNames.manifest(_novel, 12),
      );
      drive.files['dup'] = original.value;

      await mac.service().push(12);

      expect(
        drive.namesWhere((n) => n == TtsDriveNames.manifest(_novel, 12)),
        hasLength(1),
      );
    });

    test(
      'skipped segments keep their audio, and memo and voice go too',
      () async {
        final id = await mac.generate(
          12,
          [10, 11],
          skip: {1},
          refWav: 'voice_a.wav',
        );
        await mac.repository.updateSegmentMemo(id, 0, 'メモ');

        await mac.service().push(12);

        final segments = manifestOnDrive(12).segments;
        expect(segments[1].skip, isTrue);
        expect(segments[1].audio, isNotNull);
        expect(segments[0].memo, 'メモ');
        expect(segments[0].refWav, 'voice_a.wav');
      },
    );
  });

  group('read (5.2)', () {
    test(
      'an episode only on Drive comes down under this device\'s file name',
      () async {
        await mac.generate(12, [10, 11, 12]);
        await mac.service().push(12);

        await ipad.service().pull(12);

        final episode = await ipad.repository.findEpisodeByFileName(
          ipad.fileOf(12),
        );
        expect(ipad.fileOf(12), '012_第12話.txt');
        expect(episode!.status, TtsEpisodeStatus.completed);
        expect(episode.sampleRate, 24000);
        expect(episode.textHash, manifestOnDrive(12).textHash);
        expect(await ipad.samples(12), [10, 11, 12]);
        expect(await ipad.stateOf(12), EpisodeTransferState.same);
        expect(ipad.pulled, ['012_第12話.txt']);
      },
    );

    test('edits come down with the audio', () async {
      final id = await mac.generate(12, [10, 11], skip: {1});
      await mac.repository.updateSegmentMemo(id, 0, 'メモ');
      await mac.service().push(12);

      await ipad.service().pull(12);

      final ep = await ipad.repository.findEpisodeByFileName(ipad.fileOf(12));
      final segments = await ipad.repository.getSegments(ep!.id);
      expect(segments[1].skip, isTrue);
      expect(segments[0].memo, 'メモ');
    });

    test('only segments that differ here are fetched', () async {
      await mac.generate(12, [10, 11, 12]);
      await mac.service().push(12);
      await ipad.service().pull(12);
      final id = (await mac.repository.findEpisodeByFileName(
        mac.fileOf(12),
      ))!.id;
      await mac.repository.updateSegmentAudio(id, 2, wavOf(42), 1);
      await mac.service().push(12);
      drive.log.clear();

      await ipad.service().pull(12);

      expect(
        drive.log.where((l) => l.startsWith('download tts-audio')).toList(),
        hasLength(1),
      );
      expect(await ipad.samples(12), [10, 11, 42]);
    });

    test(
      'a version missing an MP3 fails and leaves this device alone',
      () async {
        await mac.generate(12, [10, 11]);
        await mac.service().push(12);
        await ipad.generate(12, [5]);
        final gone = drive.files.keys.firstWhere(
          (id) => drive.files[id]!.name.startsWith('tts-audio-'),
        );
        drive.files.remove(gone);

        await expectLater(
          ipad.service().pull(12),
          throwsA(isA<DriveVersionIncompleteException>()),
        );
        expect(await ipad.samples(12), [5]);
      },
    );

    test('a version for another text is refused', () async {
      await mac.generate(12, [10]);
      await mac.service().push(12);
      File(p.join(ipad.folder.path, ipad.fileOf(12))).writeAsStringSync('改稿');

      await expectLater(
        ipad.service().pull(12),
        throwsA(isA<TransferBlockedException>()),
      );
      expect(await ipad.samples(12), isEmpty);
    });
  });

  group('batches and confirmation (5.3)', () {
    test(
      'episodes another device changed are listed for confirmation',
      () async {
        for (final ep in [4, 5, 9]) {
          await mac.generate(ep, [ep]);
          await ipad.generate(ep, [ep]);
        }
        await mac.service().runBatch(TransferDirection.push, [4, 5, 9]);
        await ipad.service().runBatch(TransferDirection.pull, [4, 5, 9]);
        ipad.clock = DateTime.utc(2026, 12, 11);
        await ipad.service().runBatch(TransferDirection.push, [4, 9]);
        // iPad wrote 4 and 9 again; Mac's baseline is still the older version.

        final confirmations = await mac.service().confirmationsFor(
          TransferDirection.push,
          [4, 5, 9],
        );

        expect([for (final c in confirmations) c.episode], [4, 9]);
        expect(confirmations.first.writtenBy, 'iPad');
        expect(confirmations.first.writtenAt, DateTime.utc(2026, 12, 11));
      },
    );

    test('a read over changes here asks for confirmation', () async {
      await mac.generate(3, [1]);
      await mac.service().push(3);
      await ipad.service().pull(3);
      final id = (await ipad.repository.findEpisodeByFileName(
        ipad.fileOf(3),
      ))!.id;
      await ipad.repository.updateSegmentMemo(id, 0, '直した');

      final confirmations = await ipad.service().confirmationsFor(
        TransferDirection.pull,
        [3],
      );

      expect([for (final c in confirmations) c.episode], [3]);
    });

    test('a batch runs the episodes it is given, in order', () async {
      for (final ep in [1, 2, 3]) {
        await mac.generate(ep, [ep]);
      }

      final outcome = await mac.service().runBatch(TransferDirection.push, [
        1,
        2,
        3,
      ]);

      expect(outcome.done, [1, 2, 3]);
      expect(outcome.cancelled, isFalse);
      expect(outcome.error, isNull);
    });

    test('progress counts episodes and files', () async {
      await mac.generate(1, [1, 2]);
      await mac.generate(2, [3]);
      final progress = <TransferProgress>[];

      await mac.service().runBatch(TransferDirection.push, [
        1,
        2,
      ], onProgress: progress.add);

      expect(progress.last.episodesDone, 2);
      expect(progress.last.episodeCount, 2);
      expect(
        progress.any((p) => p.filesTotal == 2 && p.filesDone == 2),
        isTrue,
      );
    });
  });

  group('cancel and failure (5.4)', () {
    test(
      'a cancel during an episode keeps the earlier ones and that one as it was',
      () async {
        for (final ep in [1, 2, 3]) {
          await mac.generate(ep, [ep * 10, ep * 10 + 1]);
        }
        final cancel = TransferCancelToken();
        drive.beforeCreate = (name) {
          if (TtsDriveNames.parseAudio(name)?.episode == 2) cancel.cancel();
        };

        final outcome = await mac.service().runBatch(TransferDirection.push, [
          1,
          2,
          3,
        ], cancel: cancel);

        expect(outcome.cancelled, isTrue);
        expect(outcome.done, [1]);
        expect(drive.namesWhere((n) => n.startsWith('tts-manifest-')), [
          TtsDriveNames.manifest(_novel, 1),
        ]);
        expect(await mac.stateOf(2), EpisodeTransferState.localOnly);
        expect(await mac.stateOf(3), EpisodeTransferState.localOnly);
      },
    );

    test(
      'a cancel while the read decodes leaves this device as it was',
      () async {
        await mac.generate(12, [10, 11]);
        await mac.service().push(12);
        await ipad.generate(12, [5]);
        final cancel = TransferCancelToken();
        // After the downloads, while the episode's MP3s become WAVs.
        ipad.codec.onDecode = cancel.cancel;

        final outcome = await ipad.service().runBatch(TransferDirection.pull, [
          12,
        ], cancel: cancel);

        expect(outcome.cancelled, isTrue);
        expect(outcome.done, isEmpty);
        expect(await ipad.samples(12), [5]);
        expect(await ipad.stateOf(12), EpisodeTransferState.bothChanged);
      },
    );

    test(
      'a read failing on the network leaves this device as it was',
      () async {
        await mac.generate(12, [10, 11]);
        await mac.service().push(12);
        await ipad.generate(12, [5]);
        drive.failDownload = (name) => name.startsWith('tts-audio-');

        final outcome = await ipad.service().runBatch(TransferDirection.pull, [
          12,
        ]);

        expect(outcome.error, isNotNull);
        expect(outcome.failedEpisode, 12);
        expect(outcome.done, isEmpty);
        expect(await ipad.samples(12), [5]);
      },
    );

    test('a write failing keeps the version on Drive as it was', () async {
      await mac.generate(12, [10]);
      await mac.service().push(12);
      final before = drive.manifestJson(TtsDriveNames.manifest(_novel, 12));
      final id = (await mac.repository.findEpisodeByFileName(
        mac.fileOf(12),
      ))!.id;
      await mac.repository.updateSegmentAudio(id, 0, wavOf(50), 1);
      drive.beforeCreate = (_) => throw StateError('upload failed');

      final outcome = await mac.service().runBatch(TransferDirection.push, [
        12,
      ]);

      expect(outcome.failedEpisode, 12);
      expect(drive.manifestJson(TtsDriveNames.manifest(_novel, 12)), before);
      expect(await mac.stateOf(12), EpisodeTransferState.localChanged);
    });
  });

  group('episodes in use (5.5)', () {
    test(
      'an episode playing here is left out of a batch with its reason',
      () async {
        await mac.generate(1, [1]);
        await mac.generate(2, [2]);
        mac.activity[mac.fileOf(2)] = LocalAudioActivity.playing;

        final outcome = await mac.service().runBatch(TransferDirection.push, [
          1,
          2,
        ]);

        expect(outcome.done, [1]);
        expect(outcome.skipped, {2: TransferSkipReason.inUse});
      },
    );

    test('an episode being generated is not written', () async {
      await mac.generate(1, [1]);
      mac.activity[mac.fileOf(1)] = LocalAudioActivity.generating;

      await expectLater(
        mac.service().push(1),
        throwsA(isA<TransferBlockedException>()),
      );
      expect(audioOnDrive(1), isEmpty);
    });
  });

  group('sharing the LAME encoder with MP3 export', () {
    // The encoder keeps process-wide state, and an export encodes in its own
    // isolate, so a write must not encode while an export holds the encoder.
    test('a write waits for an export to let go of the encoder', () async {
      await mac.generate(1, [1]);
      final exportDone = Completer<void>();
      final export = mac.encoderLock.run(() => exportDone.future);

      final push = mac.service().push(1);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(mac.codec.encoded, isEmpty);

      exportDone.complete();
      await Future.wait([export, push]);
      expect(mac.codec.encoded, [1]);
    });
  });

  group('segments at their own sample rate', () {
    // A segment made again with another engine keeps that engine's rate in
    // its WAV, while the episode keeps the rate it was created with.
    test('each segment goes and comes back at its own rate', () async {
      final id = await mac.generate(12, [10, 11]);
      await mac.repository.updateSegmentAudio(
        id,
        1,
        wavOf(11, sampleRate: 22050),
        1,
      );

      await mac.service().push(12);
      await ipad.service().pull(12);

      expect(mac.codec.encodedRates, [24000, 22050]);
      expect(await ipad.rates(12), [24000, 22050]);
      expect(await ipad.samples(12), [10, 11]);
    });
  });

  group('after the version on Drive is replaced', () {
    test(
      'failing to clear a duplicate still counts the write and records it',
      () async {
        final id = await mac.generate(12, [10]);
        await mac.service().push(12);
        final manifest = drive.files.values.firstWhere(
          (f) => f.name == TtsDriveNames.manifest(_novel, 12),
        );
        drive.files['dup'] = manifest;
        await mac.repository.updateSegmentAudio(id, 0, wavOf(50), 1);
        drive.failDelete = (_) => true;
        mac.clock = mac.clock.add(const Duration(hours: 1));

        final outcome = await mac.service().runBatch(TransferDirection.push, [
          12,
        ]);

        expect(outcome.done, [12]);
        expect(outcome.error, isNull);
        expect(await mac.stateOf(12), EpisodeTransferState.same);
      },
    );
  });

  group('deleting from Drive (5.6)', () {
    test('chosen episodes leave Drive; audio here stays', () async {
      await mac.generate(1, [1]);
      await mac.generate(2, [2]);
      await mac.service().runBatch(TransferDirection.push, [1, 2]);

      await mac.service().deleteFromDrive([1]);

      final rows = await mac.service().loadStatuses();
      expect(rows[1]!.status.state, EpisodeTransferState.localOnly);
      expect(rows[2]!.status.state, EpisodeTransferState.same);
      expect(
        drive.namesWhere((n) => n.contains('-1-') || n.endsWith('-1.json')),
        isEmpty,
      );
    });
  });

  group('statuses', () {
    test('every episode on either side is listed by number', () async {
      await mac.generate(1, [1]);
      await mac.service().push(1);
      await mac.generate(2, [2]);

      final rows = await ipad.service().loadStatuses();

      expect(rows.keys.toSet(), {1});
      expect(rows[1]!.status.state, EpisodeTransferState.driveOnly);
      expect(rows[1]!.fileName, '001_第1話.txt');
      expect(rows[1]!.remote!.writtenBy, 'Mac');
    });

    test(
      'a voice the version names that this device lacks is reported',
      () async {
        await mac.generate(1, [1], refWav: 'voice_b.wav');
        await mac.service().push(1);

        final rows = await ipad.service().loadStatuses();

        expect(rows[1]!.missingVoices, {'voice_b.wav'});
      },
    );

    test('a voice this device has is not reported', () async {
      await mac.generate(1, [1], refWav: 'voice_a.wav');
      await mac.service().push(1);

      final rows = await ipad.service().loadStatuses();

      expect(rows[1]!.missingVoices, isEmpty);
    });
  });

  test(
    'the manifest on Drive is valid JSON a newer build could check',
    () async {
      await mac.generate(1, [1]);
      await mac.service().push(1);

      final json =
          jsonDecode(drive.manifestJson(TtsDriveNames.manifest(_novel, 1)))
              as Map<String, dynamic>;
      expect(json['formatVersion'], TtsDriveManifest.formatVersion);
    },
  );
}
