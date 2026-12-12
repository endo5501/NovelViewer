import '../../tts/domain/tts_drive_baseline.dart';
import 'tts_drive_manifest.dart';

/// An episode's state against Drive (spec "話ごとの状態の表示").
enum EpisodeTransferState {
  same,
  localChanged,
  driveChanged,
  bothChanged,
  textDiffers,
  localOnly,
  driveOnly,
}

/// What this device is doing with an episode's audio right now.
enum LocalAudioActivity { idle, generating, playing, editing }

/// Why an episode cannot be written to Drive.
enum PushBlock {
  /// There is no audio here to write.
  noLocalAudio,

  /// The audio here was made for an older text of the episode.
  staleAudio,

  /// Being generated, played, or edited here.
  inUse,

  /// The version on Drive came from a newer build; overwriting it would
  /// lose what this build cannot read.
  newerFormat,
}

/// Why an episode cannot be read from Drive.
enum PullBlock {
  noDriveVersion,

  /// This device has not downloaded the episode yet.
  noLocalText,

  /// The version on Drive was made for another text of the episode.
  textDiffers,

  inUse,
  newerFormat,
}

/// One segment of the audio on this device, as compared with a baseline.
class LocalSegmentView {
  final int index;
  final String text;
  final bool skip;
  final String? memo;
  final String? refWav;
  final bool hasAudio;

  /// The Drive MP3 the audio came from or went to; null when the audio
  /// changed since, or there is none.
  final String? driveAudio;

  const LocalSegmentView({
    required this.index,
    required this.text,
    required this.skip,
    required this.memo,
    required this.refWav,
    required this.hasAudio,
    required this.driveAudio,
  });
}

/// The audio of an episode on this device.
class LocalAudioView {
  /// The text hash the audio was made for (`tts_episodes.text_hash`).
  final String? textHash;
  final LocalAudioActivity activity;
  final List<LocalSegmentView> segments;

  const LocalAudioView({
    required this.textHash,
    required this.activity,
    required this.segments,
  });
}

class EpisodeTransferStatus {
  final EpisodeTransferState state;
  final PushBlock? pushBlock;
  final PullBlock? pullBlock;

  /// Writing would overwrite a version on Drive that moved since the
  /// baseline.
  final bool needsPushConfirm;

  /// Reading would overwrite audio here that moved since the baseline.
  final bool needsPullConfirm;

  const EpisodeTransferStatus({
    required this.state,
    required this.pushBlock,
    required this.pullBlock,
    required this.needsPushConfirm,
    required this.needsPullConfirm,
  });

  bool get canPush => pushBlock == null;
  bool get canPull => pullBlock == null;

  /// Taken by "write all": anything writable that is not already the same.
  bool get isBulkPushTarget => canPush && state != EpisodeTransferState.same;

  /// Taken by "read all": anything readable that is not already the same.
  bool get isBulkPullTarget => canPull && state != EpisodeTransferState.same;
}

/// Compares this device's audio of an episode with the version on Drive
/// through the [baseline] last exchanged (design D3). [localTextHash] is the
/// hash of the episode's text here, null when it is not downloaded. Null
/// when neither side has anything.
EpisodeTransferStatus? episodeTransferStatus({
  required String? localTextHash,
  required LocalAudioView? audio,
  required TtsDriveBaseline? baseline,
  required TtsDriveManifestSummary? remote,
}) {
  if (audio == null && remote == null) return null;

  final textDiffers =
      remote != null &&
      localTextHash != null &&
      remote.textHash != localTextHash;
  final localChanged =
      audio != null && (baseline == null || _differs(audio, baseline));
  final driveChanged =
      remote != null &&
      (baseline == null || remote.versionId != baseline.versionId);

  final state = switch ((audio, remote)) {
    _ when textDiffers => EpisodeTransferState.textDiffers,
    (_, null) => EpisodeTransferState.localOnly,
    (null, _) => EpisodeTransferState.driveOnly,
    _ when localChanged && driveChanged => EpisodeTransferState.bothChanged,
    _ when localChanged => EpisodeTransferState.localChanged,
    _ when driveChanged => EpisodeTransferState.driveChanged,
    _ => EpisodeTransferState.same,
  };

  final inUse = audio != null && audio.activity != LocalAudioActivity.idle;
  final newerFormat = remote != null && !remote.isReadable;

  final pushBlock = switch (audio) {
    null => PushBlock.noLocalAudio,
    _ when inUse => PushBlock.inUse,
    _ when newerFormat => PushBlock.newerFormat,
    _ when localTextHash != null && audio.textHash != localTextHash =>
      PushBlock.staleAudio,
    _ => null,
  };
  final pullBlock = switch (remote) {
    null => PullBlock.noDriveVersion,
    _ when inUse => PullBlock.inUse,
    _ when newerFormat => PullBlock.newerFormat,
    _ when localTextHash == null => PullBlock.noLocalText,
    _ when textDiffers => PullBlock.textDiffers,
    _ => null,
  };

  return EpisodeTransferStatus(
    state: state,
    pushBlock: pushBlock,
    pullBlock: pullBlock,
    needsPushConfirm: driveChanged,
    needsPullConfirm: localChanged && remote != null,
  );
}

/// Whether the audio here moved away from [baseline]: a segment added or
/// gone, its text, skip, memo or reference changed, or its audio made anew.
bool _differs(LocalAudioView audio, TtsDriveBaseline baseline) {
  if (audio.segments.length != baseline.segments.length) return true;
  final byIndex = {for (final s in baseline.segments) s.index: s};
  for (final local in audio.segments) {
    final base = byIndex[local.index];
    if (base == null ||
        base.text != local.text ||
        base.skip != local.skip ||
        base.memo != local.memo ||
        base.refWav != local.refWav) {
      return true;
    }
    final audioHere = local.hasAudio ? local.driveAudio ?? '' : null;
    if (audioHere != base.audio) return true;
  }
  return false;
}
