import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'playback_harness.dart';
import 'scripted_tts_isolate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  // A run stores the episode's state as it ends, which opens the database
  // again. Windows does not delete the folder of an open file.
  test('dispose waits for a stopped playback to end', () async {
    final h = await PlaybackHarness.withContainer();
    await h.store('1_a');
    h.open('1_a');
    final session = h.container.read(ttsPlaybackSessionProvider);
    var ended = false;
    final run = session
        .start(PlaybackHarness.textOf('1_a'))
        .whenComplete(() => ended = true);
    run.ignore();
    await waitUntil(() => h.players.isNotEmpty && h.player.played.length == 1);

    session.stop().ignore();
    await h.dispose();

    expect(ended, isTrue);
  });
}
