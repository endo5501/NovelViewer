import 'package:flutter/widgets.dart' show TextRange;
import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/text_download/providers/episode_rename_propagation.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../support/playback_harness.dart';
import '../support/scripted_tts_isolate.dart';

/// Where playback the reader starts begins.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late PlaybackHarness h;
  late TtsPlaybackSession session;

  /// What is on screen, or null for no viewer.
  TextRange? view;

  /// Six sentences of 4 characters each: sentence n starts at 4n.
  const text = '零文目。一文目。二文目。三文目。四文目。五文目。';

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    h = await PlaybackHarness.withContainer();
    session = h.container.read(ttsPlaybackSessionProvider);
    view = const TextRange(start: 0, end: 24);
    h.container.read(visibleTextProvider).attach(() => view);
  });

  tearDown(() async {
    await session.stop();
    await h.dispose();
  });

  Future<void> sounding(int count) =>
      waitUntil(() => h.players.isNotEmpty && h.player.played.length == count);

  void show(int first, int end) =>
      view = TextRange(start: first * 4, end: end * 4);

  void select(int offset) => h.container
      .read(selectedTextProvider.notifier)
      // Never const: each is a selection made anew.
      .setSelection(ViewerSelection(text: '文', plainTextOffset: offset));

  /// Starts playback, lets [sentences] sound, and stops during the last.
  /// Returns the sentence it began with.
  Future<int> playAndStop({int sentences = 1}) async {
    final starts = <int>[];
    final highlight = h.container.listen(ttsHighlightRangeProvider, (_, range) {
      if (range != null) starts.add(range.start);
    });
    final before = h.players.length;
    final run = session.start(text);
    await waitUntil(() => h.players.length > before);
    for (var i = 1; i < sentences; i++) {
      await sounding(i);
      h.player.finish();
    }
    await sounding(sentences);
    await session.stop();
    await run;
    highlight.close();
    return starts.first ~/ 4;
  }

  group('with stored audio', () {
    setUp(() async {
      await h.storeText('1_a', text);
      await h.storeText('2_b', text);
      h.open('1_a');
    });

    test('begins with the first sentence that starts on screen', () async {
      view = const TextRange(start: 6, end: 20);
      expect(await playAndStop(), 2);
    });

    test('begins with the sentence that fills the screen', () async {
      view = const TextRange(start: 9, end: 11);
      expect(await playAndStop(), 2);
    });

    test('begins at the beginning with no viewer', () async {
      view = null;
      expect(await playAndStop(), 0);
    });

    test('goes on from the stopped sentence while it is on screen', () async {
      show(1, 6);
      expect(await playAndStop(sentences: 3), 1);
      expect(await playAndStop(sentences: 2), 3);
      expect(await playAndStop(), 4);
    });

    test('goes on from it right after the stop', () async {
      final first = session.start(text);
      await sounding(1);
      h.player.finish();
      await sounding(2);
      final stopping = session.stop();
      final second = session.start(text);
      await waitUntil(() => h.players.length == 2 && h.player.isPlaying);
      expect(h.player.played.single, PlaybackHarness.wav('1_a', 1));
      await stopping;
      await session.stop();
      await Future.wait([first, second]);
    });

    test('begins on screen once the stopped sentence is not', () async {
      await playAndStop(sentences: 2);
      show(3, 6);
      expect(await playAndStop(), 3);
    });

    test('a sentence only the rest of which shows is not on screen', () async {
      await playAndStop(sentences: 2);
      view = const TextRange(start: 5, end: 24);
      expect(await playAndStop(), 2);
    });

    test('forgets the sentence when another episode is opened', () async {
      await playAndStop(sentences: 3);
      h.open('2_b');
      h.open('1_a');
      expect(await playAndStop(), 0);
    });

    test('forgets it when opening another episode is what stops', () async {
      final run = session.start(text);
      await sounding(1);
      h.player.finish();
      await sounding(2);
      h.open('2_b');
      await run;
      h.open('1_a');
      expect(await playAndStop(), 0);
    });

    test('goes on from it after a download renamed the file', () async {
      Future<void> rename(String from, String to) async {
        await h.container
            .read(episodeRenamePropagatorProvider)
            .propagate(novelFolderPath: h.folder, renames: {from: to});
        expect(h.opened, to);
      }

      await playAndStop(sentences: 3);
      await rename('1_a.txt', '01_a.txt');
      expect(await playAndStop(), 2);

      // While it plays: the rename ends the playback.
      final before = h.players.length;
      final run = session.start(text);
      await waitUntil(() => h.players.length > before);
      await sounding(1);
      h.player.finish();
      await sounding(2);
      await rename('01_a.txt', '001_a.txt');
      await run;
      expect(await playAndStop(), 3);
    });

    test('forgets it once read to the end', () async {
      show(4, 6);
      final run = session.start(text);
      await sounding(1);
      h.player.finish();
      await sounding(2);
      h.player.finish();
      await run;
      expect(await playAndStop(), 4);
    });

    test('goes on in the episode playback moved on into', () async {
      await h.container.read(ttsContinuousPlaybackProvider.notifier).set(true);
      show(5, 6);
      final run = session.start(text);
      await sounding(1);
      view = const TextRange(start: 0, end: 24);
      for (var i = 1; i <= 3; i++) {
        h.player.finish();
        await sounding(i + 1);
      }
      expect(h.opened, '2_b.txt');
      await session.stop();
      await run;
      expect(await playAndStop(), 2);
    });

    group('a selection', () {
      test('decides over the stopped sentence and the screen', () async {
        await playAndStop(sentences: 2);
        select(13);
        expect(await playAndStop(), 3);
      });

      test('decides only once', () async {
        select(4);
        expect(await playAndStop(sentences: 3), 1);
        expect(await playAndStop(), 3);
      });

      test('decides again when the same is selected anew', () async {
        select(4);
        await playAndStop(sentences: 3);
        select(4);
        expect(await playAndStop(), 1);
      });

      test('stays for others to use', () async {
        select(4);
        await playAndStop();
        expect(h.container.read(selectedTextProvider)?.text, '文');
      });
    });
  });

  test('forgets the stopped sentence when the text has changed', () async {
    await h.storeText('1_a', text);
    h.open('1_a');
    await playAndStop(sentences: 3);
    h.worker = ScriptedTtsIsolate(pending: {'改稿。'});
    final run = session.start('改稿。$text');
    await waitUntil(() => h.worker.spoken.isNotEmpty);
    expect(h.worker.spoken.single, '改稿。');
    await session.stop();
    await run;
  });

  test('goes on from the last sentence heard while one is generated', () async {
    h.worker = ScriptedTtsIsolate(pending: {'二文目。'});
    h.open('1_a');
    final run = session.start(text);
    await sounding(1);
    h.player.finish();
    await sounding(2);
    h.player.finish();
    await waitUntil(() => h.worker.spoken.length == 3);
    await session.stop();
    await run;

    h.worker = ScriptedTtsIsolate(pending: {'二文目。'});
    final again = session.start(text);
    await sounding(1);
    // Stored by the first run, so nothing was generated for it.
    expect(h.worker.spoken, isEmpty);
    expect(h.container.read(ttsHighlightRangeProvider)?.start, 4);
    await session.stop();
    await again;
  });

  test('a selection counts as unused until something sounds', () async {
    h.worker = ScriptedTtsIsolate(pending: {'三文目。'});
    h.open('1_a');
    // In a sentence that starts before what is on screen.
    view = const TextRange(start: 13, end: 24);
    select(14);
    for (var i = 0; i < 2; i++) {
      h.worker = ScriptedTtsIsolate(pending: {'三文目。'});
      final run = session.start(text);
      await waitUntil(() => h.worker.spoken.isNotEmpty);
      expect(h.worker.spoken.single, '三文目。');
      await session.stop();
      await run;
    }
  });
}
