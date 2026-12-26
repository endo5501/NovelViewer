import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/bulk_generator.dart';
import 'package:novel_viewer/features/tts_bulk_generation/data/tts_multi_episode_runner.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';
import 'package:novel_viewer/features/tts_bulk_generation/presentation/bulk_generation_screen.dart';
import 'package:novel_viewer/features/tts_bulk_generation/providers/bulk_generation_providers.dart';

import '../../../helpers/localized_material_app.dart';

BulkEpisode _episode(int n, BulkEpisodeState state, {int satisfied = 0}) =>
    BulkEpisode(
      fileName: '$n話.txt',
      path: '/novel/$n話.txt',
      state: state,
      satisfied: satisfied,
      total: 120,
    );

class _FakeGenerator implements BulkGenerator {
  _FakeGenerator(this.episodes);

  List<BulkEpisode> episodes;
  String? current;
  int loads = 0;
  int cancels = 0;

  /// Leaves a cancelled run going, as a worker slow to exit does.
  bool holdCancel = false;
  List<BulkTarget>? targets;
  late void Function(BulkProgress) onProgress;
  late void Function(String) onEpisodeDone;
  final finish = Completer<BulkOutcome>();

  @override
  BulkStartBlock? startBlock;

  @override
  Future<List<BulkEpisode>> loadEpisodes() async {
    loads++;
    return episodes;
  }

  @override
  Future<BulkEpisode?> loadEpisode(String fileName) async =>
      episodes.where((e) => e.fileName == fileName).firstOrNull;

  @override
  Future<String?> currentEpisode() async => current;

  @override
  Future<BulkOutcome> run(
    List<BulkTarget> targets, {
    required void Function(BulkProgress progress) onProgress,
    required void Function(String fileName) onEpisodeDone,
  }) {
    this.targets = targets;
    this.onProgress = onProgress;
    this.onEpisodeDone = onEpisodeDone;
    return finish.future;
  }

  @override
  void cancel() {
    cancels++;
    if (!finish.isCompleted && !holdCancel) {
      finish.complete(_outcome(cancelled: true));
    }
  }
}

BulkOutcome _outcome({
  List<String> completed = const [],
  List<BulkFailure> failures = const [],
  bool cancelled = false,
  BulkFailure? stoppedBy,
}) => BulkOutcome(
  completed: completed,
  failures: failures,
  cancelled: cancelled,
  stoppedBy: stoppedBy,
);

Future<void> _open(
  WidgetTester tester,
  _FakeGenerator generator, {
  Size size = const Size(1000, 1000),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bulkGeneratorFactoryProvider.overrideWithValue(
          ({required folderPath}) => generator,
        ),
      ],
      child: LocalizedMaterialApp(
        home: Consumer(
          builder: (context, ref, _) => Scaffold(
            body: TextButton(
              onPressed: () => showBulkGenerationScreen(
                context,
                ref,
                folderPath: '/novel',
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
}

Checkbox _checkbox(WidgetTester tester, int n) =>
    tester.widget(find.byKey(ValueKey('tts-bulk-check-$n話.txt')));

Set<int> _checked(WidgetTester tester, int count) => {
  for (var n = 1; n <= count; n++)
    if (_checkbox(tester, n).value!) n,
};

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pump();
}

void main() {
  _FakeGenerator fourStates() => _FakeGenerator([
    _episode(1, BulkEpisodeState.completed, satisfied: 120),
    _episode(2, BulkEpisodeState.partial, satisfied: 31),
    _episode(3, BulkEpisodeState.none),
    _episode(4, BulkEpisodeState.textDiffers, satisfied: 120),
    _episode(5, BulkEpisodeState.none),
  ]);

  testWidgets('lists each episode with its state', (tester) async {
    await _open(tester, fourStates());

    expect(find.text('2話'), findsOneWidget);
    expect(find.text('完了'), findsOneWidget);
    expect(find.text('一部のみ 31/120'), findsOneWidget);
    expect(find.text('未生成'), findsNWidgets(2));
    expect(find.text('本文が違う'), findsOneWidget);
  });

  testWidgets('a completed episode cannot be selected', (tester) async {
    await _open(tester, fourStates());

    expect(_checkbox(tester, 1).onChanged, isNull);
    expect(_checkbox(tester, 4).onChanged, isNotNull);
  });

  testWidgets('selects N episodes from the current one', (tester) async {
    final generator = fourStates()..current = '2話.txt';
    await _open(tester, generator);

    await _tap(tester, '今読んでいる話から選ぶ');
    expect(_checked(tester, 5), {2, 3, 5});

    await tester.enterText(find.byType(TextField), '2');
    await tester.pump();
    await _tap(tester, '今読んでいる話から選ぶ');
    expect(_checked(tester, 5), {2, 3});
    expect(find.text('2 話を生成'), findsOneWidget);
  });

  testWidgets('N must be a number above zero', (tester) async {
    await _open(tester, fourStates());
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '10',
    );

    for (final bad in ['', '0']) {
      await tester.enterText(find.byType(TextField), bad);
      await tester.pump();
      final button = tester.widget<OutlinedButton>(
        find.widgetWithText(OutlinedButton, '今読んでいる話から選ぶ'),
      );
      expect(button.onPressed, isNull, reason: '"$bad"');
    }
  });

  testWidgets('selects everything pending, and clears it', (tester) async {
    await _open(tester, fourStates());

    await _tap(tester, '未生成をすべて選ぶ');
    expect(_checked(tester, 5), {2, 3, 5});

    await _tap(tester, '選択を解除');
    expect(_checked(tester, 5), isEmpty);
    final start = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(start.onPressed, isNull);
  });

  testWidgets('runs the selection in list order and shows progress', (
    tester,
  ) async {
    final generator = fourStates();
    await _open(tester, generator);
    await _tap(tester, '未生成をすべて選ぶ');
    await _tap(tester, '3 話を生成');

    expect(
      [for (final t in generator.targets!) (t.fileName, t.path, t.rebuild)],
      [
        ('2話.txt', '/novel/2話.txt', false),
        ('3話.txt', '/novel/3話.txt', false),
        ('5話.txt', '/novel/5話.txt', false),
      ],
    );

    void report({required int sentence, required bool loading}) =>
        generator.onProgress(
          BulkProgress(
            fileName: '3話.txt',
            episode: 2,
            episodeCount: 3,
            sentence: sentence,
            sentenceCount: 130,
            loadingModel: loading,
          ),
        );
    report(sentence: 1, loading: true);
    await tester.pump();
    expect(find.text('モデルを読み込み中…'), findsOneWidget);

    report(sentence: 57, loading: false);
    await tester.pump();
    expect(find.text('2 / 3 話: 3話'), findsOneWidget);
    expect(find.text('57 / 130 文'), findsOneWidget);
    expect(find.text('モデルを読み込み中…'), findsNothing);
    expect(_checkbox(tester, 2).onChanged, isNull);
  });

  testWidgets('an episode that ends is shown so during the run', (
    tester,
  ) async {
    final generator = fourStates();
    await _open(tester, generator);
    await _tap(tester, '未生成をすべて選ぶ');
    await _tap(tester, '3 話を生成');

    generator.episodes = [
      generator.episodes.first,
      _episode(2, BulkEpisodeState.completed, satisfied: 120),
      ...generator.episodes.skip(2),
    ];
    generator.onEpisodeDone('2話.txt');
    await tester.pump();
    await tester.pump();

    expect(find.text('完了'), findsNWidgets(2));
    // Reading every episode again after each would cost N² reads.
    expect(generator.loads, 1);
  });

  testWidgets('sums up what was done and what failed', (tester) async {
    final generator = fourStates();
    await _open(tester, generator);
    await _tap(tester, '未生成をすべて選ぶ');
    await _tap(tester, '3 話を生成');
    generator.finish.complete(
      _outcome(
        completed: ['2話.txt'],
        failures: const [
          BulkFailure(
            fileName: '3話.txt',
            kind: BulkFailureKind.engine,
            reason: 'boom',
          ),
          BulkFailure(
            fileName: '5話.txt',
            kind: BulkFailureKind.textChanged,
            reason: null,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1 話の生成が終わりました。'), findsOneWidget);
    expect(find.textContaining('2 話は途中で失敗しました。'), findsOneWidget);
    expect(find.text('3話: boom'), findsOneWidget);
    expect(find.text('5話: 選んだ後に本文が変わりました'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('says why the whole run stopped', (tester) async {
    final generator = fourStates();
    await _open(tester, generator);
    await _tap(tester, '未生成をすべて選ぶ');
    await _tap(tester, '3 話を生成');
    generator.finish.complete(
      _outcome(
        stoppedBy: const BulkFailure(
          fileName: '2話.txt',
          kind: BulkFailureKind.engine,
          reason: 'unreadable model',
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('続けられないため停止しました。'), findsOneWidget);
    expect(find.text('2話: unreadable model'), findsOneWidget);
  });

  testWidgets('a stop by the reader is no failure', (tester) async {
    final generator = fourStates();
    await _open(tester, generator);
    await _tap(tester, '未生成をすべて選ぶ');
    await _tap(tester, '3 話を生成');

    await _tap(tester, '中断');
    await tester.pumpAndSettle();

    expect(generator.cancels, 1);
    expect(find.textContaining('中断しました。'), findsOneWidget);
    expect(find.textContaining('失敗'), findsNothing);
  });

  for (final (block, message) in [
    (BulkStartBlock.speaking, '読み上げを停止してから開始してください。'),
    (BulkStartBlock.modelNotReady, 'TTSモデルの再ダウンロードが必要です。設定画面から実行してください'),
  ]) {
    testWidgets('does not start while blocked: ${block.name}', (tester) async {
      final generator = fourStates()..startBlock = block;
      await _open(tester, generator);
      await _tap(tester, '未生成をすべて選ぶ');
      await _tap(tester, '3 話を生成');
      await tester.pump();

      expect(generator.targets, isNull);
      expect(find.text(message), findsOneWidget);
    });
  }

  group('a revised episode', () {
    Future<_FakeGenerator> startWithRevised(WidgetTester tester) async {
      final generator = fourStates();
      await _open(tester, generator);
      for (final n in [3, 4]) {
        await tester.tap(find.byKey(ValueKey('tts-bulk-check-$n話.txt')));
        await tester.pump();
      }
      await _tap(tester, '2 話を生成');
      await tester.pumpAndSettle();
      expect(find.text('本文が変わった話を作り直しますか？'), findsOneWidget);
      expect(generator.targets, isNull);
      return generator;
    }

    testWidgets('is rebuilt once agreed to', (tester) async {
      final generator = await startWithRevised(tester);
      await _tap(tester, '作り直す');
      await tester.pump(const Duration(seconds: 1));

      expect(
        [for (final t in generator.targets!) (t.fileName, t.rebuild)],
        [('3話.txt', false), ('4話.txt', true)],
      );
    });

    testWidgets('calls the run off when declined', (tester) async {
      final generator = await startWithRevised(tester);
      await _tap(tester, '取りやめる');
      await tester.pumpAndSettle();

      expect(generator.targets, isNull);
      expect(_checked(tester, 5), {3, 4});
    });
  });

  group('closing', () {
    Future<_FakeGenerator> running(
      WidgetTester tester, {
      Size size = const Size(1000, 1000),
    }) async {
      final generator = fourStates();
      await _open(tester, generator, size: size);
      await _tap(tester, '未生成をすべて選ぶ');
      await _tap(tester, '3 話を生成');
      return generator;
    }

    testWidgets('is immediate without a run', (tester) async {
      await _open(tester, fourStates());
      await tester.tap(find.byTooltip('閉じる'));
      await tester.pumpAndSettle();
      expect(find.byType(BulkGenerationView), findsNothing);
    });

    testWidgets('asks during a run, which goes on when declined', (
      tester,
    ) async {
      final generator = await running(tester);
      await tester.tap(find.byTooltip('閉じる'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('生成を中断しますか？'), findsOneWidget);

      await _tap(tester, '生成を続ける');
      await tester.pump(const Duration(seconds: 1));
      expect(generator.cancels, 0);
      expect(find.byType(BulkGenerationView), findsOneWidget);
    });

    testWidgets('stops the run and leaves once agreed to', (tester) async {
      final generator = await running(tester);
      // Outside the dialog: the barrier asks too.
      await tester.tapAt(const Offset(5, 5));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, '中断して閉じる');
      await tester.pumpAndSettle();

      expect(generator.cancels, 1);
      expect(find.byType(BulkGenerationView), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('a second close while the run ends does nothing', (
      tester,
    ) async {
      final generator = await running(tester);
      generator.holdCancel = true;
      await tester.tap(find.byTooltip('閉じる'));
      await tester.pump(const Duration(seconds: 1));
      await _tap(tester, '中断して閉じる');
      await tester.pump(const Duration(seconds: 1));

      await tester.tap(find.byTooltip('閉じる'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('生成を中断しますか？'), findsNothing);

      generator.finish.complete(_outcome(cancelled: true));
      await tester.pumpAndSettle();
      expect(find.byType(BulkGenerationView), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });

    testWidgets('asks on a phone, where it is a page', (tester) async {
      await running(tester, size: const Size(390, 844));
      expect(find.byType(Dialog), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('生成を中断しますか？'), findsOneWidget);
    });

    testWidgets('quitting the app ends the run first', (tester) async {
      final generator = await running(tester);

      final response = await tester.binding.handleRequestAppExit();

      expect(response, AppExitResponse.exit);
      expect(generator.cancels, 1);
      expect(generator.finish.isCompleted, isTrue);
      await tester.pumpAndSettle();
    });
  });
}
