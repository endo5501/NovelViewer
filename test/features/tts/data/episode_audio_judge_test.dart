import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:novel_viewer/features/tts/data/episode_audio_judge.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_database.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/episode_audio_state.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory folder;
  late TtsAudioDatabase database;
  late TtsAudioRepository repository;

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() {
    folder = Directory.systemTemp.createTempSync('episode_judge_');
    database = TtsAudioDatabase(folder.path);
    repository = TtsAudioRepository(database);
  });

  tearDown(() async {
    await database.close();
    folder.deleteSync(recursive: true);
  });

  const text = '文1。文2。';
  const path = '001.txt';

  void write(String content) =>
      File(p.join(folder.path, path)).writeAsStringSync(content);

  Future<void> store({
    int audio = 0,
    int skipped = 0,
    String? hashOf = text,
  }) async {
    final id = await repository.createEpisode(
      fileName: path,
      sampleRate: 24000,
      status: TtsEpisodeStatus.partial,
      textHash: hashOf == null ? null : computeContentHash(hashOf),
    );
    for (var i = 0; i < audio + skipped; i++) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: '文${i + 1}。',
        textOffset: i * 3,
        textLength: 3,
        audioData: i < audio ? Uint8List(4) : null,
        skip: i >= audio,
      );
    }
  }

  Future<JudgedEpisode?> judge() async => judgeEpisodeAudio(
    path: p.join(folder.path, path),
    coverage: await repository.getEpisodeCoverage(),
    repository: repository,
    segmenter: const TextSegmenter(),
  );

  test('every sentence has audio or is skipped: complete', () async {
    write(text);
    await store(audio: 1, skipped: 1);
    final judged = await judge();
    expect(judged!.state, EpisodeAudioState.completed);
    expect(judged.text, text);
    expect((judged.satisfied, judged.total), (2, 2));
  });

  test('a missing sentence: partial', () async {
    write(text);
    await store(audio: 1);
    expect((await judge())!.state, EpisodeAudioState.partial);
  });

  test('nothing stored: none', () async {
    write(text);
    expect((await judge())!.state, EpisodeAudioState.none);
  });

  test('revised text: differs, whatever is stored', () async {
    write(text);
    await store(audio: 2, hashOf: '改稿前。');
    expect((await judge())!.state, EpisodeAudioState.textDiffers);
  });

  test(
    'an old episode without a hash is taken to match and given one',
    () async {
      write(text);
      await store(audio: 2, hashOf: null);
      expect((await judge())!.state, EpisodeAudioState.completed);
      final episode = await repository.findEpisodeByFileName(path);
      expect(episode!.textHash, computeContentHash(text));
    },
  );

  test('a file that cannot be read has no answer', () async {
    expect(await judge(), isNull);
  });

  test('nothing to read aloud: complete', () async {
    write('');
    expect((await judge())!.state, EpisodeAudioState.completed);
  });
}
