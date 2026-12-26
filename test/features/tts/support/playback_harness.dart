import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:novel_viewer/features/app_update/providers/update_providers.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/data/novel_database.dart';
import 'package:novel_viewer/features/novel_metadata_db/domain/novel_metadata.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/synthesis_foreground_gate.dart';
import 'package:novel_viewer/features/tts/data/text_segmenter.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/data/tts_engine_type.dart';
import 'package:novel_viewer/features/tts/data/tts_playback_controller.dart';
import 'package:novel_viewer/features/tts/data/wav_writer.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/synthesis_foreground_gate_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_database_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_model_readiness_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/shared/database/folder_db_key.dart';
import 'package:novel_viewer/shared/utils/content_hash.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../helpers/db_provider_container.dart';
import 'scripted_tts_isolate.dart';

/// A player a test finishes one sentence at a time.
class ManualAudioPlayer implements TtsAudioPlayer {
  final _states = StreamController<TtsPlayerState>.broadcast();
  String? _file;
  bool isPlaying = false;

  /// Keeps [pause] from returning, as a busy player does.
  Completer<void>? pausing;
  bool isDisposed = false;

  /// What each played file held, in the order they were played.
  final played = <Uint8List>[];

  double speed = 1;

  /// The speed each played file began at.
  final playedAt = <double>[];

  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;

  @override
  Stream<TtsPlayerState> get playerStateStream => _states.stream;

  @override
  Future<void> setFilePath(String path) async => _file = path;

  @override
  Future<void> play() async {
    isPlaying = true;
    played.add(File(_file!).readAsBytesSync());
    playedAt.add(speed);
    _states.add(TtsPlayerState.playing);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    _states.add(TtsPlayerState.paused);
    await pausing?.future;
  }

  @override
  Future<void> stop() async {
    isPlaying = false;
    _states.add(TtsPlayerState.stopped);
  }

  @override
  Future<void> dispose() async {
    isDisposed = true;
    await _states.close();
  }

  /// Ends the sentence being played.
  void finish() {
    isPlaying = false;
    _states.add(TtsPlayerState.completed);
  }
}

/// A stopwatch whose time a test sets.
class ManualStopwatch implements Stopwatch {
  @override
  Duration elapsed = Duration.zero;

  @override
  bool isRunning = false;

  @override
  void start() => isRunning = true;

  @override
  void stop() => isRunning = false;

  @override
  void reset() => elapsed = Duration.zero;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A novel folder on disk and the providers read-aloud playback works with.
class PlaybackHarness {
  PlaybackHarness._(this.root, this.folder, this._novels);

  final Directory root;
  final String folder;
  final NovelDatabase _novels;
  late final List<Override> overrides;
  late ProviderContainer container;

  /// The players made so far, one for each run.
  final players = <ManualAudioPlayer>[];
  ScriptedTtsIsolate worker = ScriptedTtsIsolate();
  TtsModelReadiness readiness = TtsModelReadiness.ready;

  ManualAudioPlayer get player => players.last;

  /// Follows the app's lifecycle only as far as a test tells it to.
  final gate = AppLifecycleForegroundGate();

  /// Measures how long the current episode has sounded.
  final stopwatch = ManualStopwatch();

  /// Creates episodes named [episodes], each reading `<name>一。<name>二。`.
  /// Makes no container: a widget test hands [overrides] to its own scope and
  /// sets [container] from it.
  static Future<PlaybackHarness> create({
    List<String> episodes = const ['1_a', '2_b', '3_c'],
  }) async {
    final root = Directory.systemTemp.createTempSync('playback_');
    final folder = p.join(root.path, 'novel');
    Directory(folder).createSync();
    final h = PlaybackHarness._(
      root,
      folder,
      NovelDatabase(dbDirPath: root.path),
    );
    for (final name in episodes) {
      h.write(name, textOf(name));
    }
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    h.overrides = [
      sharedPreferencesProvider.overrideWithValue(prefs),
      libraryPathProvider.overrideWithValue(root.path),
      appVersionLabelProvider.overrideWithValue('test'),
      novelDatabaseProvider.overrideWithValue(h._novels),
      ttsEngineTypeProvider.overrideWith(_Qwen3.new),
      ttsModelDirProvider.overrideWithValue('/fake/model'),
      ttsModelReadinessProvider.overrideWith((ref, _) => h.readiness),
      ttsAudioPlayerFactoryProvider.overrideWithValue(() {
        h.players.add(ManualAudioPlayer());
        return h.players.last;
      }),
      ttsIsolateFactoryProvider.overrideWithValue(() => h.worker),
      ttsTemporaryDirectoryProvider.overrideWithValue(() async => root),
      ttsBufferDrainDelayProvider.overrideWithValue(Duration.zero),
      synthesisForegroundGateProvider.overrideWithValue(h.gate),
      ttsStopwatchFactoryProvider.overrideWithValue(() => h.stopwatch),
    ];
    return h;
  }

  static Future<PlaybackHarness> withContainer({
    List<String> episodes = const ['1_a', '2_b', '3_c'],
  }) async {
    final h = await create(episodes: episodes);
    h.container = ProviderContainer(overrides: h.overrides);
    return h;
  }

  static String textOf(String name) => '$name一。$name二。';

  String path(String name) => p.join(folder, '$name.txt');

  void write(String name, String text) =>
      File(path(name)).writeAsStringSync(text);

  /// A WAV that differs for each sentence, so a test can tell what sounded.
  static Uint8List wav(String name, int index) => WavWriter.toBytes(
    audio: Float32List.fromList([
      for (final unit in '$name$index'.codeUnits) unit / 65536,
    ]),
    sampleRate: 24000,
  );

  TtsAudioRepository get repository => TtsAudioRepository(
    container.read(ttsAudioDatabaseProvider(folderDbKey(folder))),
  );

  /// Stores audio for the first [sentences] of [name]'s two sentences.
  Future<int> store(
    String name, {
    int sentences = 2,
    int skipped = 0,
    String? madeFrom,
  }) async {
    final id = await repository.createEpisode(
      fileName: '$name.txt',
      sampleRate: 24000,
      status: sentences + skipped == 2
          ? TtsEpisodeStatus.completed
          : TtsEpisodeStatus.partial,
      textHash: computeContentHash(madeFrom ?? textOf(name)),
    );
    for (var i = 0; i < sentences + skipped; i++) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: '$name${i == 0 ? '一' : '二'}。',
        textOffset: i * (name.length + 2),
        textLength: name.length + 2,
        audioData: i < sentences ? wav(name, i) : null,
        skip: i >= sentences,
      );
    }
    return id;
  }

  /// Makes [name] read [text], and stores audio for all of it.
  Future<void> storeText(String name, String text) async {
    write(name, text);
    final id = await repository.createEpisode(
      fileName: '$name.txt',
      sampleRate: 24000,
      status: TtsEpisodeStatus.completed,
      textHash: computeContentHash(text),
    );
    final sentences = const TextSegmenter().splitIntoSentences(text);
    for (final (i, sentence) in sentences.indexed) {
      await repository.insertSegment(
        episodeId: id,
        segmentIndex: i,
        text: sentence.text,
        textOffset: sentence.offset,
        textLength: sentence.length,
        audioData: wav(name, i),
      );
    }
  }

  /// Lists the folder as a novel, so what is read in it is recorded.
  Future<void> register() => container
      .read(novelRepositoryProvider)
      .upsert(
        NovelMetadata(
          siteType: 'test',
          novelId: 'novel',
          title: 'novel',
          url: '',
          folderName: 'novel',
          episodeCount: 3,
          downloadedAt: DateTime(2026),
        ),
      );

  void open(String name) => container
      .read(selectedFileProvider.notifier)
      .selectFile(FileEntry(name: '$name.txt', path: path(name)));

  String? get opened => container.read(selectedFileProvider)?.name;

  Future<void> dispose() async {
    // Unlike a stop, quitting waits for the playback to end. Until then it
    // writes files, and may open the database again.
    await container.read(ttsPlaybackSessionProvider).didRequestAppExit();
    await disposeContainerWithDatabases(container);
    await disposeFiles();
  }

  /// For a widget test, whose scope disposes the container.
  Future<void> disposeFiles() async {
    await _novels.close();
    root.deleteSync(recursive: true);
  }
}

class _Qwen3 extends TtsEngineTypeNotifier {
  @override
  TtsEngineType build() => TtsEngineType.qwen3;
}
