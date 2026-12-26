import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../../../shared/utils/content_hash.dart';
import '../../text_viewer/data/text_file_reader.dart';
import '../../tts/data/synthesis_foreground_gate.dart';
import '../../tts/data/text_segmenter.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../../tts/data/tts_dictionary_repository.dart';
import '../../tts/data/tts_episode_generator.dart';
import '../../tts/data/tts_session.dart';
import '../../tts/domain/tts_engine_config.dart';
import 'sleep_inhibitor.dart';

/// An episode to generate.
class BulkTarget {
  const BulkTarget({
    required this.fileName,
    required this.path,
    this.rebuild = false,
  });

  final String fileName;
  final String path;

  /// The reader agreed to discard audio made from an earlier text.
  final bool rebuild;
}

@immutable
class BulkProgress {
  const BulkProgress({
    required this.fileName,
    required this.episode,
    required this.episodeCount,
    required this.sentence,
    required this.sentenceCount,
    required this.loadingModel,
  });

  final String fileName;

  /// Counted from 1, as is [sentence], which counts all of the episode's
  /// sentences and not only those being generated.
  final int episode;
  final int episodeCount;
  final int sentence;
  final int sentenceCount;
  final bool loadingModel;

  @override
  bool operator ==(Object other) =>
      other is BulkProgress &&
      other.fileName == fileName &&
      other.episode == episode &&
      other.episodeCount == episodeCount &&
      other.sentence == sentence &&
      other.sentenceCount == sentenceCount &&
      other.loadingModel == loadingModel;

  @override
  int get hashCode => Object.hash(
    fileName,
    episode,
    episodeCount,
    sentence,
    sentenceCount,
    loadingModel,
  );

  @override
  String toString() =>
      'BulkProgress($fileName $episode/$episodeCount, '
      '$sentence/$sentenceCount, loading: $loadingModel)';
}

enum BulkFailureKind {
  /// The engine failed: loading its model, or on a sentence.
  engine,

  /// The episode's text could not be read.
  unreadable,

  /// The text is not the one its audio was made from, and the reader was not
  /// asked about it: it changed after the selection.
  textChanged,

  /// The database refused the audio.
  storage,
}

@immutable
class BulkFailure {
  const BulkFailure({
    required this.fileName,
    required this.kind,
    required this.reason,
  });

  final String fileName;
  final BulkFailureKind kind;

  /// What the engine or the system said, if anything.
  final String? reason;

  @override
  bool operator ==(Object other) =>
      other is BulkFailure &&
      other.fileName == fileName &&
      other.kind == kind &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(fileName, kind, reason);

  @override
  String toString() => 'BulkFailure($fileName, ${kind.name}, $reason)';
}

class BulkOutcome {
  const BulkOutcome({
    required this.completed,
    required this.failures,
    required this.cancelled,
    required this.stoppedBy,
  });

  final List<String> completed;

  /// Episodes given up, after which the run went on.
  final List<BulkFailure> failures;
  final bool cancelled;

  /// What ended the run before its last episode, or null.
  final BulkFailure? stoppedBy;
}

/// Generates the audio of several episodes, one after another, in one
/// session, so that the model is loaded once (design D3).
///
/// A runner serves one [run].
class TtsMultiEpisodeRunner {
  TtsMultiEpisodeRunner({
    required TtsAudioRepository repository,
    TtsDictionaryRepository? dictionaryRepository,
    required TextSegmenter segmenter,
    required TtsSession Function() sessionFactory,
    required SynthesisForegroundGate foregroundGate,
    required SleepInhibitor sleepInhibitor,
  }) : _repository = repository,
       _dictionaryRepository = dictionaryRepository,
       _segmenter = segmenter,
       _sessionFactory = sessionFactory,
       _gate = foregroundGate,
       _sleepInhibitor = sleepInhibitor;

  static final _log = Logger('tts.bulk');

  final TtsAudioRepository _repository;
  final TtsDictionaryRepository? _dictionaryRepository;
  final TextSegmenter _segmenter;
  final TtsSession Function() _sessionFactory;
  final SynthesisForegroundGate _gate;
  final SleepInhibitor _sleepInhibitor;
  final _reader = TextFileReader();

  late TtsSession _session = _sessionFactory();
  TtsEpisodeGenerator? _generator;
  final _cancelled = Completer<void>();

  /// How often the app had left the front when the work at hand began.
  int _backgroundCount = 0;

  /// Ends the run without waiting for the sentence at hand.
  void cancel() {
    if (_cancelled.isCompleted) return;
    _cancelled.complete();
    _generator?.cancel();
    // The model may be loading without a generator.
    _session.abort();
  }

  /// [onEpisodeDone] is told of each episode the run is through with, whether
  /// it was finished, given up or cut short.
  Future<BulkOutcome> run({
    required List<BulkTarget> targets,
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    void Function(BulkProgress progress)? onProgress,
    void Function(String fileName)? onEpisodeDone,
  }) async {
    final completed = <String>[];
    final failures = <BulkFailure>[];
    BulkFailure? stoppedBy;
    await _sleepInhibitor.acquire();
    try {
      for (final (index, target) in targets.indexed) {
        if (_cancelled.isCompleted) break;
        BulkFailure failed(BulkFailureKind kind, String? reason) =>
            BulkFailure(fileName: target.fileName, kind: kind, reason: reason);

        final String text;
        try {
          text = await _reader.readFile(target.path);
        } catch (e) {
          failures.add(failed(BulkFailureKind.unreadable, '$e'));
          onEpisodeDone?.call(target.fileName);
          continue;
        }

        final TtsGenerationOutcome outcome;
        try {
          final revised = await _revisedEpisode(target.fileName, text);
          if (revised != null && !target.rebuild) {
            failures.add(failed(BulkFailureKind.textChanged, null));
            onEpisodeDone?.call(target.fileName);
            continue;
          }
          outcome = await _generate(
            target,
            text,
            discard: revised,
            config: config,
            resolveRefWavPath: resolveRefWavPath,
            report: (sentence, sentenceCount) => onProgress?.call(
              BulkProgress(
                fileName: target.fileName,
                episode: index + 1,
                episodeCount: targets.length,
                sentence: sentence,
                sentenceCount: sentenceCount,
                loadingModel: !_session.modelLoaded,
              ),
            ),
          );
        } catch (e, st) {
          // The engine reports its failures as outcomes, so what is thrown
          // here is the database's: a full disk would meet every episode.
          _log.warning('Bulk generation stopped', e, st);
          stoppedBy = failed(BulkFailureKind.storage, '$e');
          onEpisodeDone?.call(target.fileName);
          break;
        }

        onEpisodeDone?.call(target.fileName);
        switch (outcome) {
          case TtsGenerationCompleted():
            completed.add(target.fileName);
          case TtsGenerationCancelled():
            break;
          case TtsGenerationFailed(:final kind, :final reason):
            final failure = failed(BulkFailureKind.engine, reason);
            if (kind == TtsGenerationFailureKind.modelLoad ||
                _session.workerDied) {
              stoppedBy = failure;
            } else {
              failures.add(failure);
            }
        }
        if (stoppedBy != null) break;
      }
    } finally {
      await _session.dispose();
      await _sleepInhibitor.release();
    }
    return BulkOutcome(
      completed: completed,
      failures: failures,
      cancelled: _cancelled.isCompleted,
      stoppedBy: stoppedBy,
    );
  }

  /// The stored episode of [fileName] when its audio was made from another
  /// text than [text], or null.
  Future<int?> _revisedEpisode(String fileName, String text) async {
    final episode = await _repository.findEpisodeByFileName(fileName);
    final storedHash = episode?.textHash;
    if (storedHash == null || storedHash == computeContentHash(text)) {
      return null;
    }
    return episode!.id;
  }

  /// [discard] is the stored episode to delete first, or null.
  Future<TtsGenerationOutcome> _generate(
    BulkTarget target,
    String text, {
    required int? discard,
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    required void Function(int sentence, int sentenceCount) report,
  }) async {
    var stale = discard;
    TtsEpisodeGenerator? generator;
    while (true) {
      if (_cancelled.isCompleted) return const TtsGenerationCancelled();
      TtsGenerationOutcome? outcome;
      if (stale != null) {
        // What is stored goes only once its replacement can be made.
        outcome = await _loadModel(
          config,
          () => report(1, _segmenter.splitIntoSentences(text).length),
        );
        if (outcome == null) {
          await _repository.deleteEpisode(stale);
          stale = null;
        }
      }
      if (outcome == null) {
        if (generator == null) {
          generator = _generator = TtsEpisodeGenerator(
            session: _session,
            repository: _repository,
            dictionaryRepository: _dictionaryRepository,
            textSegmenter: _segmenter,
          );
          await generator.load(
            text: text,
            fileName: target.fileName,
            sampleRate: config.sampleRate,
            stripTextTags: config.stripsTextTags,
          );
          if (_cancelled.isCompleted) return const TtsGenerationCancelled();
        }
        final episode = generator;
        var sentence = 0;
        outcome = await episode.generateAll(
          config: config,
          resolveRefWavPath: resolveRefWavPath,
          onSegmentStart: (index) => sentence = index + 1,
          // Before the load and again before the synthesis: the app may have
          // left the front while the model was loading.
          beforeWork: () async {
            await _comeToFront();
            report(sentence, episode.segments.length);
          },
        );
      }
      if (outcome is! TtsGenerationFailed || !_leftTheFront) return outcome;

      // iOS refuses GPU work in the background, which may be what failed.
      _log.info('Generation cut off by the background; retrying');
      // A load may be overdue only because the app was suspended, with the
      // worker still inside it. The same worker loads again after that one;
      // another would hold a second model beside it.
      if (outcome.kind == TtsGenerationFailureKind.modelLoad &&
          !_session.workerDied) {
        continue;
      }
      // Whether the native engine is usable after a refused synthesis is not
      // assumed: a new session continues from the same sentence.
      final old = _session;
      _session = _sessionFactory();
      generator?.session = _session;
      await old.dispose();
    }
  }

  /// Loads the model with the app in front, before and after. Returns null
  /// once it is loaded.
  Future<TtsGenerationOutcome?> _loadModel(
    TtsEngineConfig config,
    void Function() report,
  ) async {
    await _comeToFront();
    if (_cancelled.isCompleted) return const TtsGenerationCancelled();
    report();
    final loaded = await _session.ensureModelLoaded(config);
    if (_cancelled.isCompleted) return const TtsGenerationCancelled();
    if (!loaded) {
      return TtsGenerationFailed(
        TtsGenerationFailureKind.modelLoad,
        _session.lastModelLoadError,
      );
    }
    await _comeToFront();
    return _cancelled.isCompleted ? const TtsGenerationCancelled() : null;
  }

  /// Waits for the app to be in front, or for a cancel.
  Future<void> _comeToFront() async {
    if (!_gate.isForeground) {
      await Future.any([_gate.whenForeground(), _cancelled.future]);
    }
    _backgroundCount = _gate.backgroundCount;
  }

  bool get _leftTheFront =>
      !_gate.isForeground || _gate.backgroundCount != _backgroundCount;
}
