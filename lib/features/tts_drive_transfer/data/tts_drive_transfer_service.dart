import 'dart:convert';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../progress_sync/data/drive_app_data_client.dart';
import '../../tts/data/lame_encoder_lock.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../../tts/domain/tts_drive_baseline.dart';
import '../../tts/domain/tts_episode_status.dart';
import '../../tts/domain/tts_segment_summary.dart';
import '../domain/drive_names.dart';
import '../domain/episode_transfer_state.dart';
import '../domain/tts_drive_manifest.dart';
import 'local_episode_index.dart';
import 'segment_audio_worker.dart';
import 'segment_mp3_codec.dart';
import 'transfer_control.dart';
import 'tts_drive_library.dart';

final _log = Logger('tts_drive_transfer');

enum TransferDirection { push, pull }

/// Why a batch left an episode out.
enum TransferSkipReason {
  /// Being generated, played or edited here.
  inUse,

  /// Its state does not allow the operation (see [EpisodeTransferStatus]).
  notAllowed,
}

/// The operation is not allowed for the episode in its current state.
class TransferBlockedException implements Exception {
  final int episode;
  final Object reason;

  const TransferBlockedException(this.episode, this.reason);

  @override
  String toString() => 'TransferBlockedException(episode $episode: $reason)';
}

/// The version on Drive names an MP3 that is not there: another device's
/// write was cut short, or two wrote at once. Writing it again fixes it.
class DriveVersionIncompleteException implements Exception {
  final int episode;

  const DriveVersionIncompleteException(this.episode);

  @override
  String toString() => 'DriveVersionIncompleteException(episode $episode)';
}

/// An episode as the management screen shows it.
class EpisodeTransferRow {
  final int episode;

  /// The episode's file here, or null when it is not downloaded.
  final String? fileName;
  final EpisodeTransferStatus status;
  final TtsDriveManifestSummary? remote;

  /// Reference voices the version here or the one to be read names, that
  /// this device does not have.
  final Set<String> missingVoices;

  const EpisodeTransferRow({
    required this.episode,
    required this.fileName,
    required this.status,
    required this.remote,
    required this.missingVoices,
  });
}

/// An episode an operation would overwrite after it moved since the
/// baseline, with the Drive version's writer.
class TransferConfirmation {
  final int episode;
  final String? writtenBy;
  final DateTime? writtenAt;

  const TransferConfirmation({
    required this.episode,
    required this.writtenBy,
    required this.writtenAt,
  });
}

class TransferProgress {
  final int episodeCount;
  final int episodesDone;
  final int? currentEpisode;
  final int filesDone;
  final int filesTotal;

  const TransferProgress({
    required this.episodeCount,
    required this.episodesDone,
    required this.currentEpisode,
    required this.filesDone,
    required this.filesTotal,
  });
}

typedef TransferProgressCallback = void Function(TransferProgress progress);

class BatchOutcome {
  final List<int> done;
  final Map<int, TransferSkipReason> skipped;
  final bool cancelled;
  final int? failedEpisode;
  final Object? error;

  const BatchOutcome({
    required this.done,
    required this.skipped,
    required this.cancelled,
    required this.failedEpisode,
    required this.error,
  });
}

/// What the management screen does with one novel's audio on Drive.
abstract interface class TtsDriveNovelTransfers {
  Future<Map<int, EpisodeTransferRow>> loadStatuses();

  Future<List<TransferConfirmation>> confirmationsFor(
    TransferDirection direction,
    List<int> episodes,
  );

  Future<BatchOutcome> runBatch(
    TransferDirection direction,
    List<int> episodes, {
    TransferCancelToken? cancel,
    TransferProgressCallback? onProgress,
  });

  /// Deletes [episodes]' versions from Drive; the audio here stays.
  Future<void> deleteFromDrive(List<int> episodes);
}

/// Writes and reads one novel's TTS audio to and from the shared version on
/// Drive (spec tts-audio-drive-transfer, design D6).
class TtsDriveTransferService implements TtsDriveNovelTransfers {
  TtsDriveTransferService({
    required DriveFiles drive,
    required SegmentAudioCodec codec,
    required TtsAudioRepository repository,
    required LocalEpisodeIndex index,
    required this.novelId,
    required this.title,
    required this.deviceName,
    LocalAudioActivity Function(String fileName)? activityOf,
    bool Function(String voice)? voiceExists,
    void Function(String fileName)? onEpisodePulled,
    DateTime Function()? now,
    String Function()? newVersionId,
    LameEncoderLock? encoderLock,
    this.bitrateKbps = defaultSegmentBitrateKbps,
  }) : _drive = drive,
       _encoderLock = encoderLock ?? lameEncoderLock,
       _codec = codec,
       _repository = repository,
       _index = index,
       _activityOf = activityOf ?? ((_) => LocalAudioActivity.idle),
       _voiceExists = voiceExists ?? ((_) => true),
       _onEpisodePulled = onEpisodePulled,
       _now = now ?? (() => DateTime.now().toUtc()),
       _newVersionId = newVersionId ?? const Uuid().v4;

  final DriveFiles _drive;
  final SegmentAudioCodec _codec;
  final TtsAudioRepository _repository;
  final LocalEpisodeIndex _index;
  final String novelId;
  final String? title;
  final String deviceName;
  final int bitrateKbps;
  final LocalAudioActivity Function(String fileName) _activityOf;
  final bool Function(String voice) _voiceExists;
  final void Function(String fileName)? _onEpisodePulled;
  final DateTime Function() _now;
  final String Function() _newVersionId;
  final LameEncoderLock _encoderLock;

  static const _manifestMime = 'application/json';
  static const _audioMime = 'audio/mpeg';
  static const _concurrency = 4;

  // --- statuses -------------------------------------------------------------

  /// Every episode with audio here or a version on Drive, by episode number.
  @override
  Future<Map<int, EpisodeTransferRow>> loadStatuses() async {
    final remotes = await _remoteSummaries();
    final localFiles = <int, String>{};
    for (final fileName in (await _repository.getAllEpisodeStatuses()).keys) {
      final episode = _index.episodeOf(fileName);
      if (episode != null) localFiles.putIfAbsent(episode, () => fileName);
    }
    final rows = <int, EpisodeTransferRow>{};
    for (final episode in {...remotes.keys, ...localFiles.keys}) {
      final row = await _row(episode, remotes[episode]);
      if (row != null) rows[episode] = row;
    }
    return rows;
  }

  Future<EpisodeTransferRow?> _row(
    int episode,
    TtsDriveManifestSummary? remote,
  ) async {
    final fileName = _index.fileOf(episode)?.fileName;
    final local = fileName == null ? null : await _localAudio(fileName);
    final status = episodeTransferStatus(
      localTextHash: await _index.textHashOf(episode),
      audio: local?.view,
      baseline: local?.baseline,
      remote: remote,
    );
    if (status == null) return null;
    return EpisodeTransferRow(
      episode: episode,
      fileName: fileName,
      status: status,
      remote: remote,
      missingVoices: await _missingVoices(local, remote, status),
    );
  }

  Future<Set<String>> _missingVoices(
    _LocalAudio? local,
    TtsDriveManifestSummary? remote,
    EpisodeTransferStatus status,
  ) async {
    final voices = <String>{
      for (final s in local?.segments ?? const <TtsSegmentSummary>[])
        ?s.refWavPath,
    };
    final willRead =
        remote != null &&
        status.canPull &&
        status.state != EpisodeTransferState.same &&
        status.state != EpisodeTransferState.localChanged;
    if (willRead) {
      final manifest = await _downloadManifest(remote);
      voices.addAll([for (final s in manifest.segments) ?s.refWav]);
    }
    return {
      for (final voice in voices)
        if (voice.isNotEmpty && !_voiceExists(voice)) voice,
    };
  }

  /// The newest manifest of each episode. Duplicates (a retried create can
  /// leave two) resolve to the one written last.
  Future<Map<int, TtsDriveManifestSummary>> _remoteSummaries() async {
    final files = TtsDriveNames.manifestsOf(
      await _drive.list(TtsDriveNames.novelManifestsQuery(novelId)),
      novelId,
    );
    final byEpisode = <int, TtsDriveManifestSummary>{};
    for (final file in files) {
      final summary = TtsDriveManifestSummary.fromFile(file);
      if (summary == null) continue;
      final known = byEpisode[summary.episode];
      if (known == null || summary.writtenAt.isAfter(known.writtenAt)) {
        byEpisode[summary.episode] = summary;
      }
    }
    return byEpisode;
  }

  Future<_LocalAudio?> _localAudio(String fileName) async {
    final episode = await _repository.findEpisodeByFileName(fileName);
    if (episode == null) return null;
    final segments = await _repository.getSegmentSummaries(episode.id);
    final driveAudio = await _repository.getSegmentDriveAudio(episode.id);
    final activity = _activityOf(fileName);
    return _LocalAudio(
      episodeId: episode.id,
      status: episode.status,
      textHash: episode.textHash,
      segments: segments,
      driveAudio: driveAudio,
      baseline: await _repository.findDriveBaseline(episode.id),
      view: LocalAudioView(
        textHash: episode.textHash,
        activity: activity,
        segments: [
          for (final s in segments)
            LocalSegmentView(
              index: s.segmentIndex,
              text: s.text,
              skip: s.skip,
              memo: s.memo,
              refWav: s.refWavPath,
              hasAudio: s.hasAudio,
              driveAudio: s.hasAudio ? driveAudio[s.segmentIndex] : null,
            ),
        ],
      ),
    );
  }

  // --- confirmations and batches -------------------------------------------

  /// The episodes of [episodes] that [direction] would overwrite after they
  /// moved since the baseline (spec "上書きする前の警告").
  @override
  Future<List<TransferConfirmation>> confirmationsFor(
    TransferDirection direction,
    List<int> episodes,
  ) async {
    final remotes = await _remoteSummaries();
    final out = <TransferConfirmation>[];
    for (final episode in episodes) {
      final row = await _row(episode, remotes[episode]);
      if (row == null) continue;
      final needed = switch (direction) {
        TransferDirection.push => row.status.needsPushConfirm,
        TransferDirection.pull => row.status.needsPullConfirm,
      };
      if (needed) {
        out.add(
          TransferConfirmation(
            episode: episode,
            writtenBy: row.remote?.writtenBy,
            writtenAt: row.remote?.writtenAt,
          ),
        );
      }
    }
    return out;
  }

  /// Runs [direction] over [episodes] one at a time. Stops at a cancel or the
  /// first failure; episodes finished before it keep their result, and the
  /// one under way is left as it was (design D6).
  @override
  Future<BatchOutcome> runBatch(
    TransferDirection direction,
    List<int> episodes, {
    TransferCancelToken? cancel,
    TransferProgressCallback? onProgress,
  }) async {
    final done = <int>[];
    final skipped = <int, TransferSkipReason>{};
    void report(int? current, int filesDone, int filesTotal) =>
        onProgress?.call(
          TransferProgress(
            episodeCount: episodes.length,
            episodesDone: done.length + skipped.length,
            currentEpisode: current,
            filesDone: filesDone,
            filesTotal: filesTotal,
          ),
        );

    for (final episode in episodes) {
      if (cancel?.isCancelled ?? false) {
        return _outcome(done, skipped, cancelled: true);
      }
      try {
        void progress(int filesDone, int filesTotal) =>
            report(episode, filesDone, filesTotal);
        switch (direction) {
          case TransferDirection.push:
            await _push(episode, cancel, progress);
          case TransferDirection.pull:
            await _pull(episode, cancel, progress);
        }
        done.add(episode);
      } on TransferBlockedException catch (e) {
        skipped[episode] =
            e.reason == PushBlock.inUse || e.reason == PullBlock.inUse
            ? TransferSkipReason.inUse
            : TransferSkipReason.notAllowed;
      } on TransferCancelledException {
        return _outcome(done, skipped, cancelled: true);
      } catch (e, st) {
        _log.warning('Transfer of episode $episode failed', e, st);
        return _outcome(done, skipped, failedEpisode: episode, error: e);
      }
      report(null, 0, 0);
    }
    return _outcome(done, skipped);
  }

  static BatchOutcome _outcome(
    List<int> done,
    Map<int, TransferSkipReason> skipped, {
    bool cancelled = false,
    int? failedEpisode,
    Object? error,
  }) => BatchOutcome(
    done: done,
    skipped: skipped,
    cancelled: cancelled,
    failedEpisode: failedEpisode,
    error: error,
  );

  /// Writes [episode] to Drive. Throws [TransferBlockedException] when its
  /// state does not allow it.
  Future<void> push(int episode, {TransferCancelToken? cancel}) =>
      _push(episode, cancel, null);

  /// Reads [episode] from Drive. Throws [TransferBlockedException] when its
  /// state does not allow it.
  Future<void> pull(int episode, {TransferCancelToken? cancel}) =>
      _pull(episode, cancel, null);

  @override
  Future<void> deleteFromDrive(List<int> episodes) =>
      TtsDriveLibrary(_drive).deleteEpisodes(novelId, episodes);

  // --- write ----------------------------------------------------------------

  Future<void> _push(
    int episode,
    TransferCancelToken? cancel,
    void Function(int done, int total)? progress,
  ) async {
    final remotes = await _remoteSummaries();
    final row = await _row(episode, remotes[episode]);
    final block = row?.status.pushBlock ?? PushBlock.noLocalAudio;
    if (row == null || !row.status.canPush) {
      throw TransferBlockedException(episode, block);
    }
    final fileName = row.fileName!;
    final local = (await _localAudio(fileName))!;

    // What Drive already holds for this episode.
    final manifestFiles = await _episodeManifestFiles(episode);
    final current = remotes[episode] == null
        ? null
        : await _downloadManifest(remotes[episode]!);
    final onDrive = {
      for (final s in current?.segments ?? const <TtsDriveManifestSegment>[])
        if (s.audio != null) s.audio!: s,
    };
    final audioFiles = TtsDriveNames.audioOf(
      await _drive.list(TtsDriveNames.episodeAudioQuery(novelId, episode)),
      novelId,
      episode,
    ).toList();
    final uploaded = {
      for (final f in audioFiles) TtsDriveNames.parseAudio(f.name)!.hash: f.id,
    };

    // Each segment's MP3: the one it came from when Drive still has it,
    // otherwise encoded afresh.
    final segments = <TtsDriveManifestSegment>[];
    final toUpload = <String, Uint8List>{};
    for (final s in local.segments) {
      cancel?.throwIfCancelled();
      String? audio;
      int? sampleCount;
      int? encoderDelay;
      int? bytes;
      int? sampleRate;
      if (s.hasAudio) {
        final known = local.driveAudio[s.segmentIndex];
        final reuse = known == null ? null : onDrive[known];
        if (reuse != null && uploaded.containsKey(known)) {
          audio = known;
          sampleCount = reuse.sampleCount;
          encoderDelay = reuse.encoderDelay;
          bytes = reuse.bytes;
          sampleRate = reuse.sampleRate ?? current!.sampleRate;
        } else {
          final wav = (await _repository.getSegmentByIndex(
            local.episodeId,
            s.segmentIndex,
          )).audioData!;
          // The segment's own rate: one made again with another engine
          // keeps that engine's rate, not the episode's.
          final rate = sampleRate = wavSampleRate(wav);
          // Per segment, so an export waits for one segment at most.
          final encoded = await _encoderLock.run(
            () => _codec.encode(wav, sampleRate: rate),
          );
          audio = encoded.sha256;
          sampleCount = encoded.sampleCount;
          encoderDelay = encoded.encoderDelay;
          bytes = encoded.bytes.length;
          if (!uploaded.containsKey(audio)) toUpload[audio] = encoded.bytes;
        }
      }
      segments.add(
        TtsDriveManifestSegment(
          index: s.segmentIndex,
          text: s.text,
          textOffset: s.textOffset,
          textLength: s.textLength,
          skip: s.skip,
          memo: s.memo,
          refWav: s.refWavPath,
          audio: audio,
          sampleCount: sampleCount,
          encoderDelay: encoderDelay,
          bytes: bytes,
          sampleRate: sampleRate,
        ),
      );
    }

    var filesDone = 0;
    progress?.call(0, toUpload.length);
    final newIds = await runLimited<MapEntry<String, Uint8List>, String>(
      toUpload.entries.toList(),
      (entry) async {
        final id = await _drive.create(
          TtsDriveNames.audio(novelId, episode, entry.key),
          entry.value,
          mimeType: _audioMime,
          appProperties: TtsDriveNames.audioProperties(novelId, episode),
        );
        progress?.call(++filesDone, toUpload.length);
        return id;
      },
      concurrency: _concurrency,
      cancel: cancel,
    );
    cancel?.throwIfCancelled();

    final manifest = TtsDriveManifest(
      versionId: _newVersionId(),
      novelId: novelId,
      episode: episode,
      title: title,
      textHash: local.textHash!,
      status: local.status == TtsEpisodeStatus.completed
          ? 'completed'
          : 'partial',
      sampleRate: await _sampleRateOf(fileName),
      bitrateKbps: bitrateKbps,
      writtenBy: deviceName,
      writtenAt: _now(),
      segments: segments,
    );
    await _writeManifest(episode, manifestFiles, manifest);

    // The write is final from here on: record it before any cleanup, which
    // is best-effort and must not turn a replaced version into a failure.
    await _repository.saveDriveExchange(
      local.episodeId,
      baseline: _baselineOf(manifest),
      segmentAudio: _segmentAudioOf(manifest),
    );
    try {
      for (final duplicate in manifestFiles.skip(1)) {
        await _drive.delete(duplicate.id);
      }
      final referenced = {for (final s in segments) ?s.audio};
      final keep = {...newIds};
      for (final file in audioFiles) {
        final hash = TtsDriveNames.parseAudio(file.name)!.hash;
        if (!referenced.contains(hash) && !keep.contains(file.id)) {
          await _drive.delete(file.id);
        }
      }
    } catch (e, st) {
      _log.warning('Cleanup after writing episode $episode failed', e, st);
    }
  }

  Future<int> _sampleRateOf(String fileName) async =>
      (await _repository.findEpisodeByFileName(fileName))!.sampleRate;

  Future<List<DriveFile>> _episodeManifestFiles(int episode) async =>
      TtsDriveNames.manifestsOf(
            await _drive.list(
              TtsDriveNames.episodeManifestQuery(novelId, episode),
            ),
            novelId,
          )
          .where((f) => TtsDriveNames.parseManifest(f.name)!.episode == episode)
          .toList();

  /// Writes [manifest] over the episode's manifest, or creates it. A
  /// duplicate a retried create left behind is removed by the caller.
  Future<void> _writeManifest(
    int episode,
    List<DriveFile> existing,
    TtsDriveManifest manifest,
  ) async {
    final bytes = Uint8List.fromList(utf8.encode(manifest.encode()));
    final properties = manifest.appProperties();
    if (existing.isEmpty) {
      await _drive.create(
        TtsDriveNames.manifest(novelId, episode),
        bytes,
        mimeType: _manifestMime,
        appProperties: properties,
      );
      return;
    }
    await _drive.update(
      existing.first.id,
      bytes,
      mimeType: _manifestMime,
      appProperties: properties,
    );
  }

  // --- read -----------------------------------------------------------------

  Future<void> _pull(
    int episode,
    TransferCancelToken? cancel,
    void Function(int done, int total)? progress,
  ) async {
    final remotes = await _remoteSummaries();
    final remote = remotes[episode];
    final row = await _row(episode, remote);
    if (row == null || remote == null || !row.status.canPull) {
      throw TransferBlockedException(
        episode,
        row?.status.pullBlock ?? PullBlock.noDriveVersion,
      );
    }
    final fileName = row.fileName!;
    final manifest = await _downloadManifest(remote);
    if (manifest.textHash != await _index.textHashOf(episode)) {
      throw TransferBlockedException(episode, PullBlock.textDiffers);
    }
    final local = await _localAudio(fileName);

    bool keeps(TtsDriveManifestSegment s) {
      if (s.audio == null || local == null) return false;
      final here = local.segments.where((l) => l.segmentIndex == s.index);
      return here.isNotEmpty &&
          here.first.hasAudio &&
          local.driveAudio[s.index] == s.audio;
    }

    final audioFiles = {
      for (final f in TtsDriveNames.audioOf(
        await _drive.list(TtsDriveNames.episodeAudioQuery(novelId, episode)),
        novelId,
        episode,
      ))
        TtsDriveNames.parseAudio(f.name)!.hash: f.id,
    };
    final needed = [
      for (final s in manifest.segments)
        if (s.audio != null && !keeps(s)) s,
    ];
    for (final s in needed) {
      if (!audioFiles.containsKey(s.audio)) {
        throw DriveVersionIncompleteException(episode);
      }
    }

    var filesDone = 0;
    progress?.call(0, needed.length);
    final downloaded = await runLimited<TtsDriveManifestSegment, Uint8List>(
      needed,
      (s) async {
        final bytes = await _drive.download(audioFiles[s.audio]!);
        progress?.call(++filesDone, needed.length);
        return bytes;
      },
      concurrency: _concurrency,
      cancel: cancel,
    );
    final mp3s = {
      for (var i = 0; i < needed.length; i++) needed[i].index: downloaded[i],
    };
    final byIndex = {for (final s in manifest.segments) s.index: s};
    cancel?.throwIfCancelled();

    await _repository.applyDriveVersion(
      fileName: fileName,
      sampleRate: manifest.sampleRate,
      status: manifest.status == 'completed'
          ? TtsEpisodeStatus.completed
          : TtsEpisodeStatus.partial,
      textHash: manifest.textHash,
      segments: [
        for (final s in manifest.segments)
          DriveSegmentWrite(
            index: s.index,
            text: s.text,
            textOffset: s.textOffset,
            textLength: s.textLength,
            skip: s.skip,
            memo: s.memo,
            refWavPath: s.refWav,
            sampleCount: s.sampleCount,
            keepAudio: keeps(s),
          ),
      ],
      newAudio: (index) async {
        cancel?.throwIfCancelled();
        final mp3 = mp3s[index];
        if (mp3 == null) return null;
        final s = byIndex[index]!;
        return _codec.decodeToWav(
          mp3,
          sampleRate: s.sampleRate ?? manifest.sampleRate,
          sampleCount: s.sampleCount!,
          encoderDelay: s.encoderDelay!,
        );
      },
      baseline: _baselineOf(manifest),
      segmentAudio: _segmentAudioOf(manifest),
      // Decoding takes a while on a long episode; a cancel during it must
      // leave this device as it was.
      beforeCommit: cancel?.throwIfCancelled,
    );
    _onEpisodePulled?.call(fileName);
  }

  Future<TtsDriveManifest> _downloadManifest(
    TtsDriveManifestSummary summary,
  ) async {
    final bytes = await _drive.download(summary.fileId);
    return TtsDriveManifest.decode(utf8.decode(bytes));
  }

  TtsDriveBaseline _baselineOf(TtsDriveManifest manifest) => TtsDriveBaseline(
    versionId: manifest.versionId,
    textHash: manifest.textHash,
    exchangedAt: _now(),
    segments: [
      for (final s in manifest.segments)
        TtsDriveBaselineSegment(
          index: s.index,
          text: s.text,
          skip: s.skip,
          memo: s.memo,
          refWav: s.refWav,
          audio: s.audio,
        ),
    ],
  );

  static Map<int, String> _segmentAudioOf(TtsDriveManifest manifest) => {
    for (final s in manifest.segments)
      if (s.audio != null) s.index: s.audio!,
  };
}

class _LocalAudio {
  final int episodeId;
  final TtsEpisodeStatus status;
  final String? textHash;
  final List<TtsSegmentSummary> segments;
  final Map<int, String> driveAudio;
  final TtsDriveBaseline? baseline;
  final LocalAudioView view;

  const _LocalAudio({
    required this.episodeId,
    required this.status,
    required this.textHash,
    required this.segments,
    required this.driveAudio,
    required this.baseline,
    required this.view,
  });
}
