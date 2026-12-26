import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts_bulk_generation/domain/bulk_episode.dart';

BulkEpisode _episode(int number, BulkEpisodeState state) => BulkEpisode(
  fileName: '$number.txt',
  path: '/novel/$number.txt',
  state: state,
  satisfied: 0,
  total: 10,
);

void main() {
  group('state', () {
    BulkEpisodeState stateOf({
      required int satisfied,
      int total = 3,
      String? stored = 'h',
      bool exists = true,
    }) => bulkEpisodeState(
      textHash: 'h',
      total: total,
      stored: exists ? (textHash: stored, satisfied: satisfied) : null,
    );

    test('nothing stored', () {
      expect(stateOf(satisfied: 0, exists: false), BulkEpisodeState.none);
    });
    test('stored without any audio, as an edit alone leaves it', () {
      expect(stateOf(satisfied: 0), BulkEpisodeState.none);
    });
    test('some sentences', () {
      expect(stateOf(satisfied: 2), BulkEpisodeState.partial);
    });
    test('every sentence', () {
      expect(stateOf(satisfied: 3), BulkEpisodeState.completed);
    });
    test('a revised text outweighs what is stored', () {
      expect(
        stateOf(satisfied: 3, stored: 'old'),
        BulkEpisodeState.textDiffers,
      );
    });
    test('an old episode without a hash is taken as matching', () {
      expect(stateOf(satisfied: 3, stored: null), BulkEpisodeState.completed);
    });
    test('an episode with no sentence has nothing to generate', () {
      expect(
        stateOf(satisfied: 0, total: 0, exists: false),
        BulkEpisodeState.completed,
      );
    });
  });

  group('selection', () {
    final episodes = [
      for (var i = 1; i <= 60; i++)
        _episode(i, switch (i) {
          44 => BulkEpisodeState.completed,
          45 => BulkEpisodeState.partial,
          55 => BulkEpisodeState.textDiffers,
          _ => BulkEpisodeState.none,
        }),
    ];

    test('N episodes from the one being read, without completed ones', () {
      expect(selectFromCurrent(episodes, current: '42.txt', count: 10), {
        for (final i in [42, 43, 45, 46, 47, 48, 49, 50, 51]) '$i.txt',
      });
    });

    test('stops at the last episode', () {
      expect(selectFromCurrent(episodes, current: '58.txt', count: 10), {
        '58.txt',
        '59.txt',
        '60.txt',
      });
    });

    test('counts from the first when nothing was read', () {
      expect(selectFromCurrent(episodes, current: null, count: 2), {
        '1.txt',
        '2.txt',
      });
      expect(selectFromCurrent(episodes, current: 'gone.txt', count: 1), {
        '1.txt',
      });
    });

    test('a revised episode in range is left out', () {
      expect(selectFromCurrent(episodes, current: '54.txt', count: 3), {
        '54.txt',
        '56.txt',
      });
    });

    test('all pending: neither completed nor revised', () {
      final all = selectAllPending(episodes);
      expect(all, hasLength(58));
      expect(all, contains('45.txt'));
      expect(all, isNot(contains('44.txt')));
      expect(all, isNot(contains('55.txt')));
    });

    test('only a completed episode cannot be selected at all', () {
      expect(
        [
          for (final s in BulkEpisodeState.values)
            if (_episode(1, s).selectable) s,
        ],
        [
          BulkEpisodeState.none,
          BulkEpisodeState.partial,
          BulkEpisodeState.textDiffers,
        ],
      );
    });
  });
}
