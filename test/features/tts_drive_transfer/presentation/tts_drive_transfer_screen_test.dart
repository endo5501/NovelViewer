import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/progress_sync/data/oauth/progress_sync_auth.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/transfer_control.dart';
import 'package:novel_viewer/features/tts_drive_transfer/data/tts_drive_transfer_service.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/episode_transfer_state.dart';
import 'package:novel_viewer/features/tts_drive_transfer/domain/tts_drive_manifest.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';

import '../../../helpers/localized_material_app.dart';

TtsDriveManifestSummary _remote(int episode, {String by = 'iPad'}) =>
    TtsDriveManifestSummary(
      fileId: 'm$episode',
      novelId: 'narou_a',
      episode: episode,
      textHash: 't',
      versionId: 'v$episode',
      writtenBy: by,
      writtenAt: DateTime.utc(2026, 12, 10, 9),
      totalBytes: 1000,
      segmentCount: 3,
      title: '小説A',
      isReadable: true,
    );

EpisodeTransferRow _row(
  int episode,
  EpisodeTransferState state, {
  PushBlock? pushBlock,
  PullBlock? pullBlock,
  bool remote = false,
  Set<String> missingVoices = const {},
}) => EpisodeTransferRow(
  episode: episode,
  fileName: pullBlock == PullBlock.noLocalText
      ? null
      : '0${episode}_第$episode話.txt',
  status: EpisodeTransferStatus(
    state: state,
    pushBlock: pushBlock,
    pullBlock: pullBlock,
    needsPushConfirm: false,
    needsPullConfirm: false,
  ),
  remote: remote ? _remote(episode) : null,
  missingVoices: missingVoices,
);

class _FakeTransfers implements TtsDriveNovelTransfers {
  _FakeTransfers(this.rows);

  Map<int, EpisodeTransferRow> rows;
  List<TransferConfirmation> confirmations = [];
  final batches = <(TransferDirection, List<int>)>[];
  final deleted = <List<int>>[];

  /// The batches run, as "push 2,3": a record holding a list does not
  /// compare by content.
  List<String> get batchLog => [
    for (final (direction, episodes) in batches)
      '${direction.name} ${episodes.join(',')}',
  ];
  Object? confirmationsError;
  Completer<void>? holdConfirmations;
  TransferCancelToken? lastCancel;
  TransferProgressCallback? lastProgress;
  Completer<BatchOutcome>? holdBatch;
  BatchOutcome? outcome;

  @override
  Future<Map<int, EpisodeTransferRow>> loadStatuses() async => rows;

  @override
  Future<List<TransferConfirmation>> confirmationsFor(
    TransferDirection direction,
    List<int> episodes,
  ) async {
    await holdConfirmations?.future;
    if (confirmationsError case final error?) throw error;
    return [
      for (final c in confirmations)
        if (episodes.contains(c.episode)) c,
    ];
  }

  @override
  Future<BatchOutcome> runBatch(
    TransferDirection direction,
    List<int> episodes, {
    TransferCancelToken? cancel,
    TransferProgressCallback? onProgress,
  }) async {
    batches.add((direction, episodes));
    lastCancel = cancel;
    lastProgress = onProgress;
    final hold = holdBatch;
    if (hold != null) return hold.future;
    return outcome ??
        BatchOutcome(
          done: episodes,
          skipped: const {},
          cancelled: false,
          failedEpisode: null,
          error: null,
        );
  }

  @override
  Future<void> deleteFromDrive(List<int> episodes) async =>
      deleted.add(episodes);
}

Future<void> _open(
  WidgetTester tester,
  _FakeTransfers transfers, {
  TtsDriveAccess access = TtsDriveAccess.signedIn,
}) async {
  tester.view.physicalSize = const Size(1000, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ttsDriveAccessProvider.overrideWithValue(access),
        ttsDriveServiceFactoryProvider.overrideWithValue(
          ({required folderPath, required title}) async => transfers,
        ),
      ],
      child: const LocalizedMaterialApp(
        home: Scaffold(
          body: TtsDriveTransferView(
            folderPath: '/library/narou_a',
            title: '小説A',
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _checkboxOf(int episode) =>
    find.byKey(ValueKey('tts-drive-check-$episode'));

void main() {
  group('rows (6.2)', () {
    testWidgets('each episode shows its state, writer and notes', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeTransfers({
          1: _row(1, EpisodeTransferState.same, remote: true),
          2: _row(
            2,
            EpisodeTransferState.localOnly,
            pullBlock: PullBlock.noDriveVersion,
          ),
          3: _row(
            3,
            EpisodeTransferState.driveOnly,
            pushBlock: PushBlock.noLocalAudio,
            remote: true,
            missingVoices: {'voice_a.wav'},
          ),
        }),
      );

      expect(find.text('第1話'), findsOneWidget);
      expect(find.text('同じ'), findsOneWidget);
      expect(find.text('この端末のみ'), findsOneWidget);
      expect(find.text('ドライブのみ'), findsOneWidget);
      expect(find.textContaining('iPad'), findsWidgets);
      expect(find.textContaining('voice_a.wav'), findsOneWidget);
    });

    testWidgets('an episode not downloaded here says to update the novel', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeTransfers({
          30: _row(
            30,
            EpisodeTransferState.driveOnly,
            pushBlock: PushBlock.noLocalAudio,
            pullBlock: PullBlock.noLocalText,
            remote: true,
          ),
        }),
      );

      expect(find.textContaining('本文がない'), findsOneWidget);
      expect(find.textContaining('小説を更新'), findsOneWidget);
    });

    testWidgets('an episode nothing can be done to cannot be chosen', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeTransfers({
          1: _row(
            1,
            EpisodeTransferState.localOnly,
            pushBlock: PushBlock.inUse,
            pullBlock: PullBlock.noDriveVersion,
          ),
          2: _row(
            2,
            EpisodeTransferState.localOnly,
            pullBlock: PullBlock.noDriveVersion,
          ),
        }),
      );

      expect(tester.widget<Checkbox>(_checkboxOf(1)).onChanged, isNull);
      expect(tester.widget<Checkbox>(_checkboxOf(2)).onChanged, isNotNull);
      expect(find.textContaining('再生中'), findsOneWidget);
    });

    testWidgets('needing to sign in again says so and blocks the operations', (
      tester,
    ) async {
      await _open(
        tester,
        _FakeTransfers({
          1: _row(
            1,
            EpisodeTransferState.localOnly,
            pullBlock: PullBlock.noDriveVersion,
          ),
        }),
        access: TtsDriveAccess.needsReauth,
      );

      expect(find.textContaining('再ログイン'), findsOneWidget);
      final pushAll = find.widgetWithText(FilledButton, 'すべて書き込む');
      expect(tester.widget<FilledButton>(pushAll).onPressed, isNull);
    });
  });

  group('bulk and chosen operations (6.2)', () {
    testWidgets('すべて書き込む sends the bulk targets only', (tester) async {
      final transfers = _FakeTransfers({
        1: _row(1, EpisodeTransferState.same, remote: true),
        2: _row(
          2,
          EpisodeTransferState.localOnly,
          pullBlock: PullBlock.noDriveVersion,
        ),
        3: _row(3, EpisodeTransferState.localChanged, remote: true),
      });
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();

      expect(transfers.batchLog, ['push 2,3']);
    });

    testWidgets('選んだ話を読み出す reads the chosen episodes only', (tester) async {
      final transfers = _FakeTransfers({
        11: _row(
          11,
          EpisodeTransferState.driveOnly,
          pushBlock: PushBlock.noLocalAudio,
          remote: true,
        ),
        12: _row(
          12,
          EpisodeTransferState.driveOnly,
          pushBlock: PushBlock.noLocalAudio,
          remote: true,
        ),
        13: _row(
          13,
          EpisodeTransferState.driveOnly,
          pushBlock: PushBlock.noLocalAudio,
          remote: true,
        ),
      });
      await _open(tester, transfers);

      await tester.tap(_checkboxOf(11));
      await tester.tap(_checkboxOf(12));
      await tester.pump();
      await tester.tap(find.text('選んだ話を読み出す'));
      await tester.pumpAndSettle();

      expect(transfers.batchLog, ['pull 11,12']);
    });
  });

  group('confirming an overwrite (6.3)', () {
    late _FakeTransfers transfers;

    setUp(() {
      transfers =
          _FakeTransfers({
              for (final e in [1, 4, 9])
                e: _row(
                  e,
                  e == 1
                      ? EpisodeTransferState.localOnly
                      : EpisodeTransferState.bothChanged,
                  pullBlock: e == 1 ? PullBlock.noDriveVersion : null,
                  remote: e != 1,
                ),
            })
            ..confirmations = [
              TransferConfirmation(
                episode: 4,
                writtenBy: 'iPad',
                writtenAt: DateTime.utc(2026, 12, 10, 9),
              ),
              TransferConfirmation(
                episode: 9,
                writtenBy: 'iPhone',
                writtenAt: DateTime.utc(2026, 12, 11, 9),
              ),
            ];
    });

    testWidgets('lists every episode once, with writer', (tester) async {
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      expect(dialog, findsOneWidget);
      expect(
        find.descendant(of: dialog, matching: find.textContaining('第4話')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: dialog, matching: find.textContaining('iPhone')),
        findsOneWidget,
      );
      expect(transfers.batches, isEmpty);
    });

    testWidgets('leaving them out runs the rest', (tester) async {
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('この2話を除いて続ける'));
      await tester.pumpAndSettle();

      expect(transfers.batchLog, ['push 1']);
    });

    testWidgets('overwriting runs them all', (tester) async {
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('上書きする'));
      await tester.pumpAndSettle();

      expect(transfers.batchLog, ['push 1,4,9']);
    });

    testWidgets('取りやめる runs nothing', (tester) async {
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取りやめる'));
      await tester.pumpAndSettle();

      expect(transfers.batches, isEmpty);
    });
  });

  group('deleting from Drive (6.3)', () {
    testWidgets('asks first, then deletes the chosen episodes', (tester) async {
      final transfers = _FakeTransfers({
        1: _row(1, EpisodeTransferState.same, remote: true),
        2: _row(2, EpisodeTransferState.same, remote: true),
      });
      await _open(tester, transfers);

      await tester.tap(_checkboxOf(2));
      await tester.pump();
      await tester.tap(find.text('選んだ話をドライブから削除'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(transfers.deleted, isEmpty);

      await tester.tap(find.widgetWithText(TextButton, '削除'));
      await tester.pumpAndSettle();

      expect(transfers.deleted, [
        [2],
      ]);
    });

    testWidgets('declining deletes nothing', (tester) async {
      final transfers = _FakeTransfers({
        1: _row(1, EpisodeTransferState.same, remote: true),
      });
      await _open(tester, transfers);

      await tester.tap(_checkboxOf(1));
      await tester.pump();
      await tester.tap(find.text('選んだ話をドライブから削除'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('取りやめる'));
      await tester.pumpAndSettle();

      expect(transfers.deleted, isEmpty);
    });
  });

  group('starting an operation', () {
    testWidgets('a second press before the first starts runs nothing more', (
      tester,
    ) async {
      final transfers = _FakeTransfers({
        1: _row(
          1,
          EpisodeTransferState.localOnly,
          pullBlock: PullBlock.noDriveVersion,
        ),
      })..holdConfirmations = Completer();
      await _open(tester, transfers);

      // Both presses land while the overwrite check is still on Drive.
      await tester.tap(find.text('すべて書き込む'));
      await tester.tap(find.text('すべて書き込む'), warnIfMissed: false);
      transfers.holdConfirmations!.complete();
      await tester.pumpAndSettle();

      expect(transfers.batchLog, ['push 1']);
    });

    testWidgets('a failure while checking for overwrites is shown', (
      tester,
    ) async {
      final transfers = _FakeTransfers({
        1: _row(
          1,
          EpisodeTransferState.localOnly,
          pullBlock: PullBlock.noDriveVersion,
        ),
      })..confirmationsError = const SyncReauthRequired();
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();

      expect(transfers.batches, isEmpty);
      expect(find.textContaining('再ログイン'), findsOneWidget);
      final pushAll = find.widgetWithText(FilledButton, 'すべて書き込む');
      expect(tester.widget<FilledButton>(pushAll).onPressed, isNotNull);
    });
  });

  group('progress, cancel and failure (6.4)', () {
    testWidgets('shows progress, and cancel reaches the service', (
      tester,
    ) async {
      final transfers = _FakeTransfers({
        for (final e in [1, 2, 3])
          e: _row(
            e,
            EpisodeTransferState.localOnly,
            pullBlock: PullBlock.noDriveVersion,
          ),
      })..holdBatch = Completer();
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pump();
      transfers.lastProgress!(
        const TransferProgress(
          episodeCount: 3,
          episodesDone: 1,
          currentEpisode: 2,
          filesDone: 4,
          filesTotal: 10,
        ),
      );
      await tester.pump();

      expect(find.textContaining('1 / 3'), findsOneWidget);
      expect(find.textContaining('4 / 10'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);

      await tester.tap(find.text('キャンセル'));
      await tester.pump();
      expect(transfers.lastCancel!.isCancelled, isTrue);

      transfers.holdBatch!.complete(
        const BatchOutcome(
          done: [1],
          skipped: {},
          cancelled: true,
          failedEpisode: null,
          error: null,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('キャンセルしました'), findsOneWidget);
    });

    testWidgets('a failure names the episode and the reason', (tester) async {
      final transfers =
          _FakeTransfers({
              12: _row(
                12,
                EpisodeTransferState.driveOnly,
                pushBlock: PushBlock.noLocalAudio,
                remote: true,
              ),
            })
            ..outcome = const BatchOutcome(
              done: [],
              skipped: {},
              cancelled: false,
              failedEpisode: 12,
              error: DriveVersionIncompleteException(12),
            );
      await _open(tester, transfers);

      await tester.tap(find.text('すべて読み出す'));
      await tester.pumpAndSettle();

      expect(find.textContaining('第12話'), findsWidgets);
      expect(find.textContaining('不完全'), findsOneWidget);
    });

    testWidgets('a revoked sign-in says to sign in again', (tester) async {
      final transfers =
          _FakeTransfers({
              12: _row(
                12,
                EpisodeTransferState.driveOnly,
                pushBlock: PushBlock.noLocalAudio,
                remote: true,
              ),
            })
            ..outcome = const BatchOutcome(
              done: [],
              skipped: {},
              cancelled: false,
              failedEpisode: 12,
              error: SyncReauthRequired(),
            );
      await _open(tester, transfers);

      await tester.tap(find.text('すべて読み出す'));
      await tester.pumpAndSettle();

      expect(find.textContaining('再ログイン'), findsOneWidget);
    });

    testWidgets('episodes left out because they are in use are reported', (
      tester,
    ) async {
      final transfers =
          _FakeTransfers({
              1: _row(
                1,
                EpisodeTransferState.localOnly,
                pullBlock: PullBlock.noDriveVersion,
              ),
              2: _row(
                2,
                EpisodeTransferState.localOnly,
                pullBlock: PullBlock.noDriveVersion,
              ),
            })
            ..outcome = const BatchOutcome(
              done: [1],
              skipped: {2: TransferSkipReason.inUse},
              cancelled: false,
              failedEpisode: null,
              error: null,
            );
      await _open(tester, transfers);

      await tester.tap(find.text('すべて書き込む'));
      await tester.pumpAndSettle();

      expect(find.textContaining('1話を転送しました'), findsOneWidget);
      expect(find.textContaining('1話は再生中・生成中'), findsOneWidget);
    });
  });

  group('closing while a transfer runs', () {
    // A transfer left running behind a closed screen records Drive hashes
    // from its starting snapshot, over audio regenerated in the meantime.
    Future<_FakeTransfers> openThroughEntry(
      WidgetTester tester, {
      required double width,
    }) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final transfers = _FakeTransfers({
        1: _row(
          1,
          EpisodeTransferState.localOnly,
          pullBlock: PullBlock.noDriveVersion,
        ),
      })..holdBatch = Completer();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            ttsDriveAccessProvider.overrideWithValue(TtsDriveAccess.signedIn),
            ttsDriveServiceFactoryProvider.overrideWithValue(
              ({required folderPath, required title}) async => transfers,
            ),
          ],
          child: LocalizedMaterialApp(
            home: Scaffold(
              body: Consumer(
                builder: (context, ref, _) => TextButton(
                  onPressed: () => showTtsDriveTransferScreen(
                    context,
                    ref,
                    folderPath: '/library/narou_a',
                    title: '小説A',
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('すべて書き込む'));
      await tester.pump();
      return transfers;
    }

    /// What the barrier, Escape and the system back gesture do.
    Future<void> back(WidgetTester tester) async {
      await Navigator.of(
        tester.element(find.byType(TtsDriveTransferView)),
      ).maybePop();
    }

    Future<void> finish(WidgetTester tester, _FakeTransfers transfers) async {
      transfers.holdBatch!.complete(
        const BatchOutcome(
          done: [1],
          skipped: {},
          cancelled: false,
          failedEpisode: null,
          error: null,
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('the dialog stays open until the transfer ends', (
      tester,
    ) async {
      final transfers = await openThroughEntry(tester, width: 1000);

      final close = find.byTooltip('閉じる');
      expect(
        tester
            .widget<IconButton>(
              find.ancestor(
                of: find.byIcon(Icons.close),
                matching: find.byType(IconButton),
              ),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(close, warnIfMissed: false);
      await back(tester);
      // The progress bar animates while the transfer runs: no settling.
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TtsDriveTransferView), findsOneWidget);

      await finish(tester, transfers);
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TtsDriveTransferView), findsNothing);
    });

    testWidgets('the iPhone page stays open until the transfer ends', (
      tester,
    ) async {
      final transfers = await openThroughEntry(tester, width: 400);

      await back(tester);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(TtsDriveTransferView), findsOneWidget);

      await finish(tester, transfers);
      await back(tester);
      await tester.pumpAndSettle();
      expect(find.byType(TtsDriveTransferView), findsNothing);
    });
  });
}
