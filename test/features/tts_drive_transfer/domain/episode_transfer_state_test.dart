import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/domain/tts_drive_baseline.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/episode_transfer_state.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/tts_drive_manifest.dart';

const _text = 'text-hash';

LocalSegmentView _seg(
  int index, {
  String? driveAudio = 'h',
  bool hasAudio = true,
  String? memo,
  bool skip = false,
}) => LocalSegmentView(
  index: index,
  text: '文$index。',
  skip: skip,
  memo: memo,
  refWav: null,
  hasAudio: hasAudio,
  driveAudio: driveAudio == 'h' ? 'h$index' : driveAudio,
);

TtsDriveBaselineSegment _base(int index) => TtsDriveBaselineSegment(
  index: index,
  text: '文$index。',
  skip: false,
  memo: null,
  refWav: null,
  audio: 'h$index',
);

TtsDriveBaseline _baseline({String versionId = 'v1'}) => TtsDriveBaseline(
  versionId: versionId,
  textHash: _text,
  segments: [_base(0), _base(1)],
  exchangedAt: DateTime.utc(2026, 12, 1),
);

TtsDriveManifestSummary _remote({
  String versionId = 'v1',
  String textHash = _text,
  bool readable = true,
}) => TtsDriveManifestSummary(
  fileId: 'f',
  novelId: 'n',
  episode: 12,
  textHash: textHash,
  versionId: versionId,
  writtenBy: 'iPad',
  writtenAt: DateTime.utc(2026, 12, 10),
  totalBytes: 100,
  segmentCount: 2,
  title: null,
  isReadable: readable,
);

LocalAudioView _audio({
  List<LocalSegmentView>? segments,
  LocalAudioActivity activity = LocalAudioActivity.idle,
  String textHash = _text,
}) => LocalAudioView(
  textHash: textHash,
  activity: activity,
  segments: segments ?? [_seg(0), _seg(1)],
);

EpisodeTransferStatus? _status({
  String? localText = _text,
  LocalAudioView? audio,
  TtsDriveBaseline? baseline,
  TtsDriveManifestSummary? remote,
}) => episodeTransferStatus(
  localTextHash: localText,
  audio: audio,
  baseline: baseline,
  remote: remote,
);

void main() {
  group('state', () {
    test('nothing on either side gives no row', () {
      expect(_status(), isNull);
    });

    test('read and left alone on both sides is the same', () {
      final s = _status(
        audio: _audio(),
        baseline: _baseline(),
        remote: _remote(),
      );

      expect(s!.state, EpisodeTransferState.same);
      expect(s.needsPushConfirm, isFalse);
      expect(s.needsPullConfirm, isFalse);
    });

    test('a segment made again here is changed here', () {
      final s = _status(
        audio: _audio(segments: [_seg(0), _seg(1, driveAudio: null)]),
        baseline: _baseline(),
        remote: _remote(),
      );

      expect(s!.state, EpisodeTransferState.localChanged);
      expect(s.needsPushConfirm, isFalse);
      expect(s.needsPullConfirm, isTrue);
    });

    test('only a memo changed here is changed here', () {
      final s = _status(
        audio: _audio(
          segments: [
            _seg(0),
            _seg(1, memo: 'メモ'),
          ],
        ),
        baseline: _baseline(),
        remote: _remote(),
      );

      expect(s!.state, EpisodeTransferState.localChanged);
    });

    test('a segment added here is changed here', () {
      final s = _status(
        audio: _audio(segments: [_seg(0), _seg(1), _seg(2, driveAudio: null)]),
        baseline: _baseline(),
        remote: _remote(),
      );

      expect(s!.state, EpisodeTransferState.localChanged);
    });

    test('audio dropped here is changed here', () {
      final s = _status(
        audio: _audio(
          segments: [_seg(0), _seg(1, hasAudio: false, driveAudio: null)],
        ),
        baseline: _baseline(),
        remote: _remote(),
      );

      expect(s!.state, EpisodeTransferState.localChanged);
    });

    test('another device writing since is changed on Drive', () {
      final s = _status(
        audio: _audio(),
        baseline: _baseline(),
        remote: _remote(versionId: 'v2'),
      );

      expect(s!.state, EpisodeTransferState.driveChanged);
      expect(s.needsPushConfirm, isTrue);
      expect(s.needsPullConfirm, isFalse);
    });

    test('both moving is changed on both', () {
      final s = _status(
        audio: _audio(segments: [_seg(0), _seg(1, driveAudio: null)]),
        baseline: _baseline(),
        remote: _remote(versionId: 'v2'),
      );

      expect(s!.state, EpisodeTransferState.bothChanged);
      expect(s.needsPushConfirm, isTrue);
      expect(s.needsPullConfirm, isTrue);
    });

    test('both sides without a baseline is changed on both', () {
      final s = _status(audio: _audio(), remote: _remote());

      expect(s!.state, EpisodeTransferState.bothChanged);
      expect(s.needsPushConfirm, isTrue);
      expect(s.needsPullConfirm, isTrue);
    });

    test('audio only here is here only', () {
      final s = _status(audio: _audio());

      expect(s!.state, EpisodeTransferState.localOnly);
      expect(s.canPush, isTrue);
      expect(s.pullBlock, PullBlock.noDriveVersion);
    });

    test('a version only on Drive is Drive only', () {
      final s = _status(remote: _remote());

      expect(s!.state, EpisodeTransferState.driveOnly);
      expect(s.canPull, isTrue);
      expect(s.pushBlock, PushBlock.noLocalAudio);
      expect(s.needsPullConfirm, isFalse);
    });
  });

  group('matching the text', () {
    test('another text on Drive cannot be read', () {
      final s = _status(
        audio: _audio(),
        baseline: _baseline(),
        remote: _remote(textHash: 'other'),
      );

      expect(s!.state, EpisodeTransferState.textDiffers);
      expect(s.pullBlock, PullBlock.textDiffers);
      expect(s.canPush, isTrue);
    });

    test('another text on Drive with no audio here cannot be read', () {
      final s = _status(remote: _remote(textHash: 'other'));

      expect(s!.state, EpisodeTransferState.textDiffers);
      expect(s.pullBlock, PullBlock.textDiffers);
    });

    test('an episode not downloaded here cannot be read', () {
      final s = _status(localText: null, remote: _remote());

      expect(s!.state, EpisodeTransferState.driveOnly);
      expect(s.pullBlock, PullBlock.noLocalText);
    });

    test('audio made for an older text here cannot be written', () {
      final s = _status(audio: _audio(textHash: 'older'));

      expect(s!.pushBlock, PushBlock.staleAudio);
    });
  });

  group('blocks', () {
    test('an episode being generated can be neither written nor read', () {
      final s = _status(
        audio: _audio(activity: LocalAudioActivity.generating),
        baseline: _baseline(),
        remote: _remote(versionId: 'v2'),
      );

      expect(s!.pushBlock, PushBlock.inUse);
      expect(s.pullBlock, PullBlock.inUse);
    });

    test('an episode playing or open for editing is in use', () {
      for (final activity in [
        LocalAudioActivity.playing,
        LocalAudioActivity.editing,
      ]) {
        final s = _status(
          audio: _audio(activity: activity),
          baseline: _baseline(),
          remote: _remote(versionId: 'v2'),
        );

        expect(s!.pushBlock, PushBlock.inUse, reason: '$activity');
        expect(s.pullBlock, PullBlock.inUse, reason: '$activity');
      }
    });

    test('a version from a newer build is neither read nor overwritten', () {
      final s = _status(
        audio: _audio(),
        baseline: _baseline(),
        remote: _remote(versionId: 'v2', readable: false),
      );

      expect(s!.pullBlock, PullBlock.newerFormat);
      expect(s.pushBlock, PushBlock.newerFormat);
    });
  });

  group('bulk targets', () {
    test('write all takes changed and here-only, not same or Drive-only', () {
      bool target(EpisodeTransferStatus? s) => s!.isBulkPushTarget;

      expect(
        target(
          _status(audio: _audio(), baseline: _baseline(), remote: _remote()),
        ),
        isFalse,
      );
      expect(target(_status(audio: _audio())), isTrue);
      expect(target(_status(remote: _remote())), isFalse);
      expect(
        target(
          _status(
            audio: _audio(segments: [_seg(0), _seg(1, driveAudio: null)]),
            baseline: _baseline(),
            remote: _remote(),
          ),
        ),
        isTrue,
      );
    });

    test('read all takes changed and Drive-only, not same or here-only', () {
      bool target(EpisodeTransferStatus? s) => s!.isBulkPullTarget;

      expect(
        target(
          _status(audio: _audio(), baseline: _baseline(), remote: _remote()),
        ),
        isFalse,
      );
      expect(target(_status(remote: _remote())), isTrue);
      expect(target(_status(audio: _audio())), isFalse);
      expect(target(_status(remote: _remote(textHash: 'other'))), isFalse);
      expect(
        target(
          _status(
            audio: _audio(),
            baseline: _baseline(),
            remote: _remote(versionId: 'v2'),
          ),
        ),
        isTrue,
      );
    });
  });
}
