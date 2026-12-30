import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../shared/database/folder_db_key.dart';
import '../../../shared/utils/content_hash.dart';
import '../../../shared/utils/temp_directory_utils.dart';
import '../../episode_navigation/domain/file_entry_start_intent.dart';
import '../../episode_navigation/providers/pending_file_entry_intent_provider.dart';
import '../../file_browser/data/file_system_service.dart';
import '../../file_browser/providers/file_browser_providers.dart';
import '../../reading_context/providers/reading_context_providers.dart';
import '../../text_viewer/data/text_file_reader.dart';
import '../../text_viewer/providers/text_viewer_providers.dart';
import '../data/episode_audio_judge.dart';
import '../data/text_segmenter.dart';
import '../data/tts_adapters.dart';
import '../data/tts_audio_repository.dart';
import '../data/tts_dictionary_repository.dart';
import '../data/tts_engine_type.dart';
import '../data/tts_isolate.dart';
import '../data/tts_playback_controller.dart';
import '../data/tts_streaming_controller.dart';
import '../domain/episode_audio_state.dart';
import '../domain/tts_engine_config.dart';
import 'bulk_generation_running_provider.dart';
import 'synthesis_foreground_gate_provider.dart';
import 'text_segmenter_provider.dart';
import 'tts_audio_database_provider.dart';
import 'tts_audio_state_provider.dart';
import 'tts_model_readiness_provider.dart';
import 'tts_playback_providers.dart';
import 'tts_settings_providers.dart';
import 'vacuum_lifecycle_provider.dart';

/// Makes the player of a run.
final ttsAudioPlayerFactoryProvider = Provider<TtsAudioPlayer Function()>(
  (ref) => JustAudioPlayer.new,
);

/// Makes the synthesis worker of a run.
final ttsIsolateFactoryProvider = Provider<TtsIsolate Function()>(
  (ref) => TtsIsolate.new,
);

/// Where the sentence being played is written for the player.
final ttsTemporaryDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => ensureTemporaryDirectory,
);

/// How long a finished sentence is left to leave the output buffer.
final ttsBufferDrainDelayProvider = Provider<Duration>(
  (ref) => const Duration(milliseconds: 500),
);

/// Measures how long an episode has sounded.
final ttsStopwatchFactoryProvider = Provider<Stopwatch Function()>(
  (ref) => Stopwatch.new,
);

/// Why playback ended, where the reader is to be told.
sealed class TtsPlaybackNotice {
  const TtsPlaybackNotice();
}

/// A sentence had to be generated and the engine's models are not ready.
class TtsPlaybackModelNotReady extends TtsPlaybackNotice {
  const TtsPlaybackModelNotReady();
}

/// Loading the model or generating a sentence failed.
class TtsPlaybackFailed extends TtsPlaybackNotice {
  const TtsPlaybackFailed({
    required this.reason,
    required this.engine,
    required this.modelDir,
    required this.fileName,
  });

  final String? reason;
  final TtsEngineType engine;
  final String modelDir;
  final String fileName;
}

/// Playback ended before [episode], whose audio is not complete.
class TtsPlaybackNextIncomplete extends TtsPlaybackNotice {
  const TtsPlaybackNextIncomplete(this.episode);

  final String episode;
}

/// The notice waiting to be shown, or null. Whoever shows it clears it.
final ttsPlaybackNoticeProvider =
    NotifierProvider<TtsPlaybackNoticeNotifier, TtsPlaybackNotice?>(
      TtsPlaybackNoticeNotifier.new,
    );

class TtsPlaybackNoticeNotifier extends Notifier<TtsPlaybackNotice?> {
  @override
  TtsPlaybackNotice? build() => null;

  void set(TtsPlaybackNotice value) => state = value;

  void clear() => state = null;
}

/// Read-aloud playback, kept for the app's lifetime.
///
/// Not owned by a widget: the text viewer is rebuilt whenever the displayed
/// episode changes, and in the background on iOS it is not rebuilt at all.
final ttsPlaybackSessionProvider = Provider<TtsPlaybackSession>((ref) {
  final session = TtsPlaybackSession(ref);
  // Created now, not at the first playback, so a move to the background just
  // before playback starts is not missed.
  ref.read(synthesisForegroundGateProvider);
  ref.listen(selectedFileProvider, (_, next) => session._onOpened(next?.path));
  ref.listen(ttsStopRequestProvider, (_, _) => session.stop());
  ref.listen(ttsToggleRequestProvider, (_, _) => session._toggle());
  ref.listen(
    ttsPlaybackSpeedProvider,
    (_, speed) => session._run?.controller?.setSpeed(speed),
  );
  WidgetsBinding.instance.addObserver(session);
  ref.onDispose(() {
    WidgetsBinding.instance.removeObserver(session);
    session._dispose();
  });
  return session;
});

/// One playback, from its start until everything it used is released.
class _Run {
  _Run(this.path, this.text, this.selection);

  /// The episode being played. Changed before the open episode is when
  /// playback moves on, so that the change is known for its own.
  String path;

  /// The text of [path].
  String text;

  /// The selection playback started from, if it did.
  final ViewerSelection? selection;

  /// The episode playback was last to move on into.
  FileEntry? next;

  /// The episode a move is leading to, until it is entered.
  String? target;

  /// Where the next move starts from.
  String get heading => target ?? path;

  /// The moves asked for, each taken up after the one before.
  Future<void> moves = Future.value();

  TtsStreamingController? controller;
  bool stopped = false;

  /// The controller's own shutdown, once a stop has begun it.
  Future<void>? stopping;
  final _ended = Completer<void>();
}

/// The sentence playback was stopped at, starting at [offset] in the episode
/// at [path] whose text hashed to [textHash].
typedef _StoppedAt = ({String path, String textHash, int offset});

class TtsPlaybackSession with WidgetsBindingObserver {
  TtsPlaybackSession(this._ref);

  final Ref _ref;

  /// The playback going on, or null. A stop clears it at once, so a start
  /// that follows is a new run rather than one the stop still holds.
  _Run? _run;

  /// The end of the latest run, its cleanup included. The next one waits for
  /// it, because a run that is ending still writes the shared state.
  Future<void> _lastEnded = Future.value();

  /// Where the latest playback stopped, unless it read the episode to its end
  /// or another episode has been opened since.
  _StoppedAt? _stoppedAt;

  /// The selection playback has already started from. The very instance: the
  /// same range selected anew is equal to it, and is to be used again.
  ViewerSelection? _usedSelection;

  /// Plays the open episode, whose file holds [content], from the selection,
  /// from the sentence it was stopped at, or from what is on screen. Completes
  /// when the playback is over.
  Future<void> start(String content) async {
    if (_run != null) return;

    // Two sessions at once would hold two models. The bulk screen covers the
    // controls, but the playback shortcut still gets here.
    if (_ref.read(bulkGenerationRunningProvider)) return;

    final file = _ref.read(selectedFileProvider);
    final engine = _ref.read(ttsEngineTypeProvider);
    final config = TtsEngineConfig.resolveFromReader(_ref.read, engine);
    if (file == null || config.modelDir.isEmpty) return;

    final selected = _ref.read(selectedTextProvider);
    final selection = identical(selected, _usedSelection) ? null : selected;
    final startOffset =
        selection?.plainTextOffset ?? _unselectedStart(file.path, content);

    final run = _run = _Run(file.path, content, selection);
    final previous = _lastEnded;
    _lastEnded = run._ended.future;
    _ref.read(ttsPlaybackNoticeProvider.notifier).clear();
    _ref.read(activeStreamingFileProvider.notifier).set(run.path);
    try {
      await previous;
      final directory = await _ref.read(ttsTemporaryDirectoryProvider)();
      if (run.stopped) return;
      _ref
          .read(ttsGenerationProgressProvider.notifier)
          .set(TtsGenerationProgress.zero);
      final controller = run.controller = _controller(run, directory.path);
      // Not waited for: a stop must not land between here and the start. The
      // player takes it up before it plays, and later changes come after it.
      unawaited(controller.setSpeed(_ref.read(ttsPlaybackSpeedProvider)));
      final outcome = await controller.start(
        text: content,
        fileName: file.name,
        config: config,
        // Passed down rather than checked here: playing generated audio needs
        // no model, and the controller refuses only when it has to synthesize.
        modelsReady:
            _ref.read(ttsModelReadinessProvider(engine)) ==
            TtsModelReadiness.ready,
        startOffset: startOffset,
        resolveRefWavPath: _ref
            .read(voiceReferenceServiceProvider)
            ?.resolveVoiceFilePath,
      );
      if (run.stopped || !_ref.mounted) return;
      switch (outcome) {
        case TtsStartOutcome.completed || TtsStartOutcome.stopped:
          break;
        case TtsStartOutcome.nextIncomplete:
          _notifyIncomplete(run.next!);
        case TtsStartOutcome.modelNotReady:
          _notify(const TtsPlaybackModelNotReady());
        case TtsStartOutcome.failed:
          _notify(
            TtsPlaybackFailed(
              reason: controller.lastFailureReason,
              engine: engine,
              modelDir: config.modelDir,
              fileName: file.name,
            ),
          );
      }
    } finally {
      if (!run.stopped) _remember(run);
      if (identical(_run, run)) _run = null;
      // Over only when both this and a stop are: either may still write the
      // shared state, or a file the next run would use.
      try {
        await run.stopping;
      } finally {
        _release(run);
        run._ended.complete();
      }
    }
  }

  /// Where to start in the episode at [path] with nothing selected: at the
  /// sentence stopped at while it starts on screen, or else at the first
  /// sentence that does. Null for the beginning.
  int? _unselectedStart(String path, String text) {
    final view = _ref.read(visibleTextProvider).measure();
    if (view == null) return null;
    final stopped = _stoppedAt;
    if (stopped != null &&
        stopped.path == path &&
        stopped.offset >= view.start &&
        stopped.offset < view.end &&
        stopped.textHash == computeContentHash(text)) {
      return stopped.offset;
    }
    return startOffsetInView(
      _ref.read(textSegmenterProvider).splitIntoSentences(text),
      view.start,
      view.end,
    );
  }

  /// Notes where [run] ends. One that ends before anything sounded changes
  /// nothing, so that the next begins where it did.
  void _remember(_Run run) {
    final controller = run.controller;
    if (controller == null || !controller.hasSounded) return;
    _usedSelection = run.selection ?? _usedSelection;
    final offset = controller.resumeOffset;
    _stoppedAt = offset == null
        ? null
        : (
            path: run.path,
            textHash: computeContentHash(run.text),
            offset: offset,
          );
  }

  TtsStreamingController _controller(_Run run, String tempDirPath) {
    final folder = p.dirname(run.path);
    final isolateFactory = _ref.read(ttsIsolateFactoryProvider);
    return TtsStreamingController(
      read: _ref.read,
      ttsIsolate: isolateFactory(),
      isolateFactory: isolateFactory,
      audioPlayer: _ref.read(ttsAudioPlayerFactoryProvider)(),
      repository: _repository(folder),
      tempDirPath: tempDirPath,
      bufferDrainDelay: _ref.read(ttsBufferDrainDelayProvider),
      dictionaryRepository: TtsDictionaryRepository(
        _ref.read(ttsDictionaryDatabaseProvider(folderDbKey(folder))),
      ),
      foregroundGate: _ref.read(synthesisForegroundGateProvider),
      systemAudioEvents: systemAudioEvents(),
      nextEpisode: () => _following(run),
      soundingTime: _ref.read(ttsStopwatchFactoryProvider)(),
    );
  }

  /// The episode to play on into from the end of the one [run] plays, or null
  /// to end there.
  Future<TtsFollowingEpisode?> _following(_Run run) async {
    if (!_ref.read(ttsContinuousPlaybackProvider)) return null;
    final next = await _neighbour(run.path, 1);
    if (next == null) return null;
    final following = await _complete(run, next);
    // A move made meanwhile decides instead.
    if (run.stopped || run.controller!.isMoving) return null;
    if (following == null) _notifyIncomplete(next);
    return following;
  }

  /// The episode [step] places from [path] in its folder, if there is one.
  Future<FileEntry?> _neighbour(String path, int step) async {
    final episodes = await _ref.read(readingEpisodesProvider.future);
    final index = episodes.indexWhere((e) => e.path == path);
    if (index < 0) return null;
    return episodes.elementAtOrNull(index + step);
  }

  /// [episode] as [run] may go on to it, or null if its audio is incomplete.
  Future<TtsFollowingEpisode?> _complete(_Run run, FileEntry episode) async {
    final judged = await _judge(episode);
    if (judged?.state != EpisodeAudioState.completed) return null;
    run.next = episode;
    final text = judged!.text;
    return TtsFollowingEpisode(
      fileName: episode.name,
      text: text,
      isUnchanged: () => _holds(episode, text),
      onEnter: () => _enter(run, episode, text),
    );
  }

  /// Whether the file of [episode] still holds [text].
  Future<bool> _holds(FileEntry episode, String text) async {
    try {
      return await TextFileReader().readFile(episode.path) == text;
    } on FileSystemException {
      return false;
    }
  }

  /// Moves to the beginning of the next episode. Does nothing when its audio
  /// is not complete.
  Future<void> next() => _move((run) => _moveBy(run, 1));

  /// Moves to the beginning of the episode, or from there to the one before,
  /// where its audio is complete.
  Future<void> previous() => _move((run) async {
    final controller = run.controller!;
    if (controller.isNearBeginning && await _moveBy(run, -1)) return true;
    if (run.stopped) return false;
    controller.restart();
    return true;
  });

  /// Takes [move] up once those asked for before it are decided.
  Future<void> _move(Future<bool> Function(_Run run) move) async {
    final run = _run;
    if (run == null) return;
    final before = run.moves;
    final done = Completer<void>();
    run.moves = done.future;
    try {
      await before;
      if (run.stopped || run.controller == null) return;
      await move(run);
    } finally {
      done.complete();
    }
  }

  /// Judged before anything is interrupted, so a move that leads nowhere
  /// leaves the playback as it is.
  Future<bool> _moveBy(_Run run, int step) async {
    var from = run.heading;
    FileEntry? episode;
    TtsFollowingEpisode? following;
    do {
      episode = await _neighbour(from, step);
      if (episode == null) return false;
      following = await _complete(run, episode);
      if (following == null || run.stopped) return false;
      from = episode.path;
      // One with nothing to read would end at once, and playback go on from
      // it by itself, or not at all.
    } while (!await _sounds(episode));
    if (run.stopped) return false;
    run.target = episode.path;
    run.controller!.moveTo(following);
    return true;
  }

  /// Whether anything of [episode] is stored to be heard.
  Future<bool> _sounds(FileEntry episode) async {
    final repository = _repository(p.dirname(episode.path));
    final stored = await repository.findEpisodeByFileName(episode.name);
    if (stored == null) return false;
    final sentences = await repository.getSegmentSummaries(stored.id);
    return sentences.any((s) => !s.skip && s.hasAudio);
  }

  Future<JudgedEpisode?> _judge(FileEntry episode) async {
    final repository = _repository(p.dirname(episode.path));
    return judgeEpisodeAudio(
      path: episode.path,
      coverage: await repository.getEpisodeCoverage(),
      repository: repository,
      segmenter: _ref.read(textSegmenterProvider),
    );
  }

  /// Opens [episode], which reads [text], as the one [run] plays from here on.
  void _enter(_Run run, FileEntry episode, String text) {
    final left = run.path;
    run.path = episode.path;
    run.text = text;
    if (run.target == episode.path) run.target = null;
    _ref.read(activeStreamingFileProvider.notifier).set(episode.path);
    // The intent must land before the selection changes, so the viewer sees
    // it on its first build of the new episode.
    _ref
        .read(pendingFileEntryIntentProvider.notifier)
        .set(FileEntryStartIntent.fromStart);
    _ref.read(selectedFileProvider.notifier).follow(episode);
    // The episode left behind may have been generated while it played.
    _ref.invalidate(ttsAudioStateProvider(left));
    invalidateEpisodeListings(_ref.invalidate);
  }

  void _notifyIncomplete(FileEntry episode) => _notify(
    TtsPlaybackNextIncomplete(p.basenameWithoutExtension(episode.path)),
  );

  TtsAudioRepository _repository(String folder) {
    final lifecycle = _ref.read(vacuumLifecycleProvider);
    return TtsAudioRepository(
      _ref.read(ttsAudioDatabaseProvider(folderDbKey(folder))),
      onEpisodeDeleted: () => lifecycle.markDirty(folder),
    );
  }

  void _notify(TtsPlaybackNotice notice) =>
      _ref.read(ttsPlaybackNoticeProvider.notifier).set(notice);

  Future<void> pause() async => _run?.controller?.pause();

  Future<void> resume() async => _run?.controller?.resume();

  /// Pauses or resumes what is playing. Starting is left to the controls,
  /// which have the text; they are gone for a moment as the episode changes.
  void _toggle() {
    if (_run == null) return;
    switch (_ref.read(ttsPlaybackStateProvider)) {
      case TtsPlaybackState.playing || TtsPlaybackState.waiting:
        unawaited(pause());
      case TtsPlaybackState.paused:
        unawaited(resume());
      case TtsPlaybackState.stopped:
        break;
    }
  }

  Future<void> stop() async {
    final run = _run;
    if (run == null) return;
    _run = null;
    run.stopped = true;
    // Before anything is awaited: the next playback may start meanwhile.
    _remember(run);
    try {
      await (run.stopping = run.controller?.stop());
    } finally {
      _release(run);
    }
  }

  /// Gives up what [run] announced, unless a newer run has announced itself.
  void _release(_Run run) {
    if (!_ref.mounted) return;
    if (_run == null) {
      _ref.read(activeStreamingFileProvider.notifier).set(null);
    }
    _ref.invalidate(ttsAudioStateProvider(run.path));
    invalidateEpisodeListings(_ref.invalidate);
  }

  /// Takes note that the file at [from] is about to become the one at [to],
  /// its text unchanged. Ends playback of it.
  void followRename({required String from, required String to}) {
    if (_run?.path == from) unawaited(stop());
    final stopped = _stoppedAt;
    if (stopped == null || stopped.path != from) return;
    _stoppedAt = (path: to, textHash: stopped.textHash, offset: stopped.offset);
  }

  void _onOpened(String? path) {
    if (_run != null && _run!.path != path) stop();
    if (_stoppedAt?.path != path) _stoppedAt = null;
  }

  /// Completes once the latest playback is over, its cleanup included. A
  /// stopped playback still writes to its folder's database until then.
  Future<void> get ended => _lastEnded;

  /// Ends playback before the app exits.
  ///
  /// The TTS engine uses Metal GPU resources via ggml. If the process exits
  /// while Metal initialization is still running on a background thread, the
  /// C++ static destructors race with the init thread and abort.
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    await stop();
    await ended;
    return AppExitResponse.exit;
  }

  void _dispose() {
    final run = _run;
    _run = null;
    run?.stopped = true;
    run?.controller?.release();
  }
}
