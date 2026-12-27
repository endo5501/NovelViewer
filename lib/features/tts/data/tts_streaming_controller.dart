import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:logging/logging.dart';

import '../../../shared/utils/content_hash.dart';
import 'segment_player.dart';
import 'synthesis_foreground_gate.dart';
import 'text_segmenter.dart';
import 'tts_audio_repository.dart';
import '../providers/text_segmenter_provider.dart';
import 'tts_dictionary_repository.dart';
import 'tts_isolate.dart';
import 'tts_playback_controller.dart';
import 'tts_session.dart';
import 'wav_writer.dart';
import '../domain/tts_engine_config.dart';
import '../domain/tts_episode_status.dart';
import '../domain/tts_ref_wav_resolver.dart';
import '../domain/tts_segment_summary.dart';
import '../providers/tts_playback_providers.dart';

/// Reads a Riverpod provider value. Compatible with both
/// `WidgetRef.read` and `ProviderContainer.read`, which lets call sites pass
/// `ref.read` from a `ConsumerStatefulWidget` without leaking a
/// `ProviderContainer` reference into the controller (F046).
typedef Reader = T Function<T>(ProviderListenable<T> provider);

/// Result of a streaming `start()` run, letting callers distinguish a normal
/// completion, a user stop, and a genuine engine failure (F101). A `failed`
/// outcome is what the UI uses to surface an error to the user; it covers both
/// a zero-audio failure and a mid-stream failure that kept some audio.
/// [modelNotReady] means synthesis was required but the engine's models are
/// missing or predate the current pinned revision. Playback of already
/// generated audio never reports it: that path loads no model.
/// [nextIncomplete] means a following episode turned out not to have all its
/// audio, so playback ended there.
enum TtsStartOutcome {
  completed,
  stopped,
  failed,
  modelNotReady,
  nextIncomplete,
}

/// An episode to play on into. Only its stored audio is played: nothing is
/// generated for it, and nothing stored is thrown away.
class TtsFollowingEpisode {
  const TtsFollowingEpisode({
    required this.fileName,
    required this.text,
    this.isUnchanged,
    this.onEnter,
  });

  final String fileName;
  final String text;

  /// Asked just before the episode is entered: whether [text] is still what
  /// its file holds. A move may wait for a sentence to be generated first.
  final Future<bool> Function()? isUnchanged;

  /// Called once its audio is found complete, before any of it sounds.
  final void Function()? onEnter;
}

/// One episode of a run, and how it is to be played.
class _Play {
  const _Play({
    required this.text,
    required this.fileName,
    this.startOffset,
    this.storedOnly = false,
    this.isEntered = false,
    this.isUnchanged,
    this.onEnter,
  });

  _Play.following(TtsFollowingEpisode episode)
    : this(
        text: episode.text,
        fileName: episode.fileName,
        storedOnly: true,
        isEntered: true,
        isUnchanged: episode.isUnchanged,
        onEnter: episode.onEnter,
      );

  final String text;
  final String fileName;

  /// Where in [text] to start, or null for its beginning.
  final int? startOffset;

  /// Whether to play stored audio only, generating nothing.
  final bool storedOnly;

  /// Whether the episode is come to from another place, which the display is
  /// then to leave.
  final bool isEntered;
  final Future<bool> Function()? isUnchanged;
  final void Function()? onEnter;

  /// The same episode again, from its beginning.
  _Play fromBeginning() => _Play(
    text: text,
    fileName: fileName,
    storedOnly: storedOnly,
    isEntered: true,
  );
}

/// How the generation/playback loop ended, before the caller folds in a user
/// stop and the resulting episode status.
enum _PlaybackResult { finished, failed, modelNotReady, audioMissing }

class TtsStreamingController {
  static final _log = Logger('tts.streaming');

  TtsStreamingController({
    required Reader read,
    required TtsIsolate ttsIsolate,
    required TtsAudioPlayer audioPlayer,
    required TtsAudioRepository repository,
    required this.tempDirPath,
    Duration bufferDrainDelay = const Duration(milliseconds: 500),
    TtsDictionaryRepository? dictionaryRepository,
    TtsSession? session,
    SegmentPlayer? segmentPlayer,
    SynthesisForegroundGate foregroundGate = const AlwaysForegroundGate(),
    TtsIsolate Function() isolateFactory = TtsIsolate.new,
    Stream<SystemAudioEvent>? systemAudioEvents,
    Future<TtsFollowingEpisode?> Function()? nextEpisode,
    Stopwatch? soundingTime,
  }) : _read = read,
       _nextEpisode = nextEpisode,
       _soundingTime = soundingTime ?? Stopwatch(),
       _systemAudioEvents = systemAudioEvents,
       _foregroundGate = foregroundGate,
       _isolateFactory = isolateFactory,
       _repository = repository,
       _dictionaryRepository = dictionaryRepository,
       _session = session ?? TtsSession(isolate: ttsIsolate),
       _segmentPlayer =
           segmentPlayer ??
           SegmentPlayer(
             player: audioPlayer,
             bufferDrainDelay: bufferDrainDelay,
           ) {
    _segmentPlayer
      ..onSystemPause = _onSystemPause
      ..onSystemResume = _onSystemResume;
  }

  final Reader _read;
  final SynthesisForegroundGate _foregroundGate;

  /// What the system does to the audio, including between segments, where the
  /// player has nothing to pause and would not report it.
  final Stream<SystemAudioEvent>? _systemAudioEvents;

  /// Asked at the end of each episode for the one to play on into.
  final Future<TtsFollowingEpisode?> Function()? _nextEpisode;

  /// How long the current episode has sounded; time paused is left out.
  final Stopwatch _soundingTime;

  /// Whether the current episode began at its first sentence.
  bool _fromBeginning = false;

  /// What is being played.
  _Play? _current;

  /// Where a move asked for leads, until playback gets there.
  _Play? _move;

  /// Makes the worker for a fresh session, after one was given up because
  /// the app went to the background in the middle of its work.
  final TtsIsolate Function() _isolateFactory;

  /// Replaced when a run gives up a session whose work the move to the
  /// background cut off: whether the native engine is still usable after a
  /// refused GPU job is not assumed.
  TtsSession _session;
  final SegmentPlayer _segmentPlayer;
  final TtsAudioRepository _repository;
  final TtsDictionaryRepository? _dictionaryRepository;
  final String tempDirPath;
  late final TextSegmenter _textSegmenter = _read(textSegmenterProvider);

  bool _stopped = false;

  /// Set by [pause] and cleared by [resume]. While set, the loop does not
  /// start another segment: a pause can land between two segments, where
  /// pausing the player alone would not hold the next one back.
  bool _paused = false;
  Completer<void>? _resumeSignal;

  /// Set while the loop is paused because synthesis must wait for the app to
  /// come to the front. A resume in the background keeps it paused.
  bool _heldForForeground = false;

  /// Set while the loop is paused only because an interruption began between
  /// two segments, so that its end may let playback go on.
  bool _gapInterrupted = false;

  /// Whether the loop is generating a segment, so [resume] can report
  /// `waiting` rather than claim something is playing.
  bool _generating = false;
  final _writtenFiles = <String>[];

  /// Counts the episodes of a run, to keep their temporary files apart: the
  /// player may still hold the last file of the one before.
  int _episodeNumber = 0;
  String? _lastFailureReason;

  /// Why the last [start] failed, or `null` if it completed, was stopped, or
  /// failed without an explanation from the engine.
  ///
  /// [start] returns a [TtsStartOutcome] enum and disposes its session on the
  /// way out, so this is the only way for the UI to tell the user *what* went
  /// wrong rather than just *that* something did.
  String? get lastFailureReason => _lastFailureReason;

  /// Plays the episode [text] of [fileName], and then those `nextEpisode`
  /// names, all with one player and one session: playback is not stopped
  /// between them, so a pause or an interruption there is held like any other.
  Future<TtsStartOutcome> start({
    required String text,
    required String fileName,
    required TtsEngineConfig config,
    required bool modelsReady,
    required String Function(String fileName)? resolveRefWavPath,
    int? startOffset,
  }) async {
    _stopped = false;
    _paused = false;
    _heldForForeground = false;
    _generating = false;
    _lastFailureReason = null;
    _current = null;
    _move = null;
    _episodeNumber = 0;
    _gapInterrupted = false;
    _hasSounded = false;
    _resumeOffset = null;
    final systemEvents = _systemAudioEvents?.listen(_onSystemAudioEvent);
    try {
      var play = _Play(
        text: text,
        fileName: fileName,
        startOffset: startOffset,
      );
      while (true) {
        _current = play;
        final outcome = await _playEpisode(
          play,
          config: config,
          modelsReady: modelsReady,
          resolveRefWavPath: resolveRefWavPath,
        );
        if (_stopped) return TtsStartOutcome.stopped;
        // A move leaves the episode whatever became of it.
        if (_move == null) {
          if (outcome != TtsStartOutcome.completed) return outcome;
          _resumeOffset = null;
          final next = await _nextEpisode?.call();
          if (_stopped) return TtsStartOutcome.stopped;
          if (_move == null) {
            if (next == null) return outcome;
            _move = _Play.following(next);
          }
        }
        await _segmentPlayer.settle();
        await _cleanupFiles();
        if (_stopped) return TtsStartOutcome.stopped;
        _episodeNumber++;
        // Together, with nothing awaited between: a move that lands from here
        // on is a new one, and its skip has to hold.
        play = _move!;
        _move = null;
        _segmentPlayer.endSkip();
      }
    } finally {
      if (!_stopped) {
        _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.stopped);
        _read(ttsHighlightRangeProvider.notifier).set(null);
      }
      await systemEvents?.cancel();
      // Always release isolate + segment-player resources and clear temp
      // files, even on early exit (model-load failure, exception).
      await _session.dispose();
      if (!_stopped) {
        await _segmentPlayer.dispose();
      }
      // After a stop too: a file still being written while stop() cleaned up
      // was not listed yet.
      await _cleanupFiles();
    }
  }

  /// Whether any sentence has begun to sound in this run.
  bool get hasSounded => _hasSounded;
  bool _hasSounded = false;

  /// Where playback of the current episode would go on, in plain-text
  /// coordinates: the sentence that began to sound last, or the beginning of
  /// an episode just entered. Null once the episode is read to its end.
  int? get resumeOffset => _resumeOffset;
  int? _resumeOffset;

  /// Within this much of an episode's beginning, a move back leads to the
  /// episode before rather than to the beginning again.
  static const _nearBeginning = Duration(seconds: 3);

  /// Whether playback stands at the beginning of an episode, or is about to.
  bool get isNearBeginning =>
      _move != null ||
      (_fromBeginning && _soundingTime.elapsed < _nearBeginning);

  /// Whether a move was asked for and playback has not got there yet.
  bool get isMoving => _move != null;

  /// Leaves the current episode for [episode], whose audio is to be complete.
  /// A paused playback stays paused.
  void moveTo(TtsFollowingEpisode episode) =>
      _leaveFor(_Play.following(episode));

  /// Goes back to the beginning of the current episode, or of the one a move
  /// is leading to.
  void restart() {
    final current = _current;
    if (current == null || _move != null) return;
    _leaveFor(current.fromBeginning());
  }

  /// A sentence being generated is waited for and stored: cutting it off
  /// would cost the worker, and with it the loaded model.
  void _leaveFor(_Play play) {
    if (_stopped) return;
    _move = play;
    _soundingTime.stop();
    // What it waited to generate is no longer what is to be played.
    _heldForForeground = false;
    _gapInterrupted = false;
    unawaited(_segmentPlayer.skip());
    _releaseWaiters();
  }

  /// Whether the loop is to leave the current episode.
  bool get _leaving => _stopped || _move != null;

  void _enter(void Function()? onEnter) {
    _resumeOffset = 0;
    _read(ttsHighlightRangeProvider.notifier).set(null);
    _read(
      ttsGenerationProgressProvider.notifier,
    ).set(TtsGenerationProgress.zero);
    onEnter?.call();
  }

  /// Plays one episode. With [_Play.storedOnly] it is left untouched, and not
  /// entered, unless every sentence has audio or is skipped.
  Future<TtsStartOutcome> _playEpisode(
    _Play play, {
    required TtsEngineConfig config,
    required bool modelsReady,
    required String Function(String fileName)? resolveRefWavPath,
  }) async {
    final _Play(:text, :fileName, :startOffset, :storedOnly, :onEnter) = play;
    _soundingTime
      ..stop()
      ..reset();
    _fromBeginning = false;
    if (!(await play.isUnchanged?.call() ?? true)) {
      return TtsStartOutcome.nextIncomplete;
    }
    if (_stopped) return TtsStartOutcome.stopped;
    final textHash = computeContentHash(text);
    final segments = _textSegmenter.splitIntoSentences(text);
    if (segments.isEmpty) {
      if (play.isEntered) _enter(onEnter);
      return TtsStartOutcome.completed;
    }

    // Engine-config-derived values used for episode bookkeeping. The fallback
    // refWavPath only applies to Irodori-TTS (Piper does no voice cloning).
    final fallbackRefWavPath = config.synthesisFallbackRefWavPath;

    // Check existing episode
    var episode = await _repository.findEpisodeByFileName(fileName);
    int? episodeId;

    if (storedOnly && (episode == null || episode.textHash != textHash)) {
      return TtsStartOutcome.nextIncomplete;
    }
    if (episode != null) {
      if (episode.textHash != null && episode.textHash == textHash) {
        // Text unchanged - reuse existing data
        episodeId = episode.id;
      } else {
        // Text changed - delete and start fresh
        await _repository.deleteEpisode(episode.id);
        episode = null;
      }
    }

    final isNew = episodeId == null;
    episodeId ??= await _repository.createEpisode(
      fileName: fileName,
      sampleRate: config.sampleRate,
      status: TtsEpisodeStatus.generating,
      refWavPath: fallbackRefWavPath,
      textHash: textHash,
    );

    // Without the audio, which is read as each segment's turn comes: a whole
    // episode's WAVs run to tens of megabytes, and reading them all would
    // leave a silence where playback moves on to another episode.
    final dbSegments = await _repository.getSegmentSummaries(episodeId);
    final dbSegmentMap = <int, TtsSegmentSummary>{
      for (final row in dbSegments) row.segmentIndex: row,
    };

    if (storedOnly) {
      for (var i = 0; i < segments.length; i++) {
        final row = dbSegmentMap[i];
        if (row == null || !(row.skip || row.hasAudio)) {
          return TtsStartOutcome.nextIncomplete;
        }
      }
      // Nothing is generated from here on: only stored audio is ever moved
      // on to. Held for hours, a loaded model invites iOS to end the app in
      // the background. Not waited for, so that the next sentence is not late.
      unawaited(_session.dispose());
    }
    // A stop leaves the reader at the episode they stopped.
    if (_stopped) return TtsStartOutcome.stopped;
    if (play.isEntered) {
      _enter(onEnter);
      // The episode stays open when it is played from its beginning again, so
      // only this leads the view there. While paused no sentence would.
      if (onEnter == null) {
        _read(ttsHighlightRangeProvider.notifier).set(
          TextRange(
            start: segments.first.offset,
            end: segments.first.offset + segments.first.length,
          ),
        );
      }
    }

    // Start playback with on-demand generation.
    //
    // Note: failure detection here assumes `ensureModelLoaded`/`synthesize`
    // actually return. If the worker isolate dies and the completer never
    // resolves, this loop hangs and the status is never updated. That hang
    // (missing timeout / isolate liveness monitoring) is tracked separately as
    // F144 and is out of scope for this change.
    final result = await _startPlayback(
      episodeId: episodeId,
      segments: segments,
      dbSegmentMap: dbSegmentMap,
      config: config,
      fallbackRefWavPath: fallbackRefWavPath,
      modelsReady: modelsReady,
      startOffset: startOffset,
      resolveRefWavPath: resolveRefWavPath,
      storedOnly: storedOnly,
    );

    // Resolve the terminal status. A user stop and an engine failure both
    // exit the loop early, but only a failure (F101) is surfaced as an
    // error: a stop keeps `partial`, while a failure with no usable audio
    // deletes the episode so the file reverts to `none` instead of showing
    // a phantom "ready" episode.
    if (_stopped) {
      await _repository.updateEpisodeStatus(
        episodeId,
        TtsEpisodeStatus.partial,
      );
      return TtsStartOutcome.stopped;
    }
    if (result != _PlaybackResult.finished) {
      // Read the cause before `finally` disposes the session: the caller
      // only gets a TtsStartOutcome enum back, so the reason has to be
      // stashed here or it is gone by the time the UI can ask for it.
      // A run fails either loading the model or synthesizing; each clears
      // its own reason when it starts, so at most one of these is set.
      _lastFailureReason =
          _session.lastSynthesisError ?? _session.lastModelLoadError;
      // Use a COUNT query rather than loading every segment's WAV blob just
      // to test for presence of audio on this (failure) path. Audio-only,
      // NOT the satisfied-count: an episode whose only rows are skipped
      // holds nothing playable, and keeping it would show a "partially
      // generated" badge for a file with no audio in it.
      final hasAudio = await _repository.getAudioSegmentCount(episodeId) > 0;
      if (hasAudio || storedOnly) {
        await _repository.updateEpisodeStatus(
          episodeId,
          TtsEpisodeStatus.partial,
        );
      } else {
        await _repository.deleteEpisode(episodeId);
      }
      return switch (result) {
        _PlaybackResult.modelNotReady => TtsStartOutcome.modelNotReady,
        _PlaybackResult.audioMissing => TtsStartOutcome.nextIncomplete,
        _ => TtsStartOutcome.failed,
      };
    }
    // Left by a move before its first sentence was stored: an episode without
    // audio would be offered for playback.
    if (_move != null &&
        isNew &&
        await _repository.getAudioSegmentCount(episodeId) == 0) {
      await _repository.deleteEpisode(episodeId);
      return TtsStartOutcome.completed;
    }
    // The loop only covers `startOffset` onward, so a run that starts
    // mid-episode can finish with earlier segments still ungenerated.
    // Claiming `completed` there would show the file as fully generated and
    // let an MP3 export silently drop the missing prefix.
    final generatedCount = await _repository.getGeneratedSegmentCount(
      episodeId,
    );
    await _repository.updateEpisodeStatus(
      episodeId,
      generatedCount >= segments.length
          ? TtsEpisodeStatus.completed
          : TtsEpisodeStatus.partial,
    );
    return TtsStartOutcome.completed;
  }

  /// Runs the generation/playback loop. A user stop (`_stopped`) also exits
  /// early but reports [_PlaybackResult.finished]; the caller distinguishes it.
  Future<_PlaybackResult> _startPlayback({
    required int episodeId,
    required List<TextSegment> segments,
    required Map<int, TtsSegmentSummary> dbSegmentMap,
    required TtsEngineConfig config,
    required String? fallbackRefWavPath,
    required bool modelsReady,
    required String Function(String fileName)? resolveRefWavPath,
    required bool storedOnly,
    int? startOffset,
  }) async {
    var playbackResult = _PlaybackResult.finished;

    // Determine starting segment from the freshly segmented text. Resolving
    // it against the stored rows instead would restrict the start position to
    // segments that already have a DB row, which on a partially generated
    // episode means the last generated one.
    final startIndex = startSegmentIndexForOffset(segments, startOffset);
    _fromBeginning = startIndex == 0;

    // Count segments needing generation for progress tracking
    int totalToGenerate = 0;
    for (var i = startIndex; i < segments.length; i++) {
      final dbRow = dbSegmentMap[i];
      if (dbRow != null && dbRow.skip) continue;
      if (dbRow == null || !dbRow.hasAudio) {
        totalToGenerate++;
      }
    }
    int generatedSoFar = 0;

    if (totalToGenerate > 0) {
      _read(
        ttsGenerationProgressProvider.notifier,
      ).set(TtsGenerationProgress(current: 0, total: totalToGenerate));
    }

    // Loaded once, when first needed, to avoid N+1 DB queries in the segment
    // loop.
    final dict = _dictionaryRepository;
    List<TtsDictionaryEntry>? dictEntries;
    final gone = <int>{};

    for (var i = startIndex; i < segments.length; i++) {
      if (_leaving) break;

      final dbRow = dbSegmentMap[i];

      // Excluded from reading aloud: neither generate nor play, and leave the
      // highlight where it is. Checked before the audio because skipping
      // keeps any recording the segment already had.
      if (dbRow != null && dbRow.skip) continue;

      final storedAudio = dbRow != null && dbRow.hasAudio
          ? await _repository.getSegmentAudio(episodeId, i)
          : null;
      if (_leaving) break;
      if (storedAudio == null && storedOnly) {
        playbackResult = _PlaybackResult.audioMissing;
        break;
      }
      // Its audio went away since the episode was opened, so it was not
      // counted as one to generate.
      if (storedAudio == null &&
          dbRow != null &&
          dbRow.hasAudio &&
          gone.add(i)) {
        totalToGenerate++;
      }

      Uint8List audioData;
      int textOffset;
      int textLength;

      if (dbRow != null && storedAudio != null) {
        // Play existing audio
        audioData = storedAudio;
        textOffset = dbRow.textOffset;
        textLength = dbRow.textLength;
      } else {
        // Use edited text from DB if available, otherwise prepare the
        // original (tag brackets out for an engine that reads tags, then the
        // dictionary).
        final rawText = dbRow?.text ?? segments[i].text;
        if (dbRow == null && dict != null) {
          dictEntries ??= await dict.getEntriesSortedByLength();
          if (_leaving) break;
        }
        final synthText = dbRow == null
            ? TtsDictionaryRepository.prepareSpeechText(
                dictEntries ?? const [],
                rawText,
                stripTextTags: config.stripsTextTags,
              )
            : rawText;

        // A symbol-only line ("――‐") is its own segment, so a no-reading
        // dictionary entry empties it. An empty string fails in the engine,
        // and a synthesis failure ends the run — one such line would stop
        // playback for the rest of the episode. Record it as skipped and
        // move on. Checked before the model load so it never pays for one.
        if (synthText.trim().isEmpty) {
          await _recordBlankSegmentAsSkipped(
            episodeId: episodeId,
            segmentIndex: i,
            dbRow: dbRow,
            text: synthText,
            segment: segments[i],
          );
          // Anything reaching here was counted in `totalToGenerate`: rows
          // already marked skipped were excluded from the count and skipped
          // earlier in the loop, so what remains — no row at all, or a stored
          // row the user blanked by clearing its text — was counted.
          // Advancing keeps progress from stalling short of the total.
          generatedSoFar++;
          _read(ttsGenerationProgressProvider.notifier).set(
            TtsGenerationProgress(
              current: generatedSoFar,
              total: totalToGenerate,
            ),
          );
          continue;
        }

        // Not started in the background: iOS is reported to refuse GPU work
        // there. The segment is tried again once the reader resumes in front.
        if (!_foregroundGate.isForeground) {
          if (!await _holdForForeground()) break;
          i--;
          continue;
        }
        final backgroundCountAtStart = _foregroundGate.backgroundCount;

        // Generate on-demand. A pause stays shown as one: the segment is
        // still generated and stored, only its playback is held.
        if (!_paused) {
          _read(
            ttsPlaybackStateProvider.notifier,
          ).set(TtsPlaybackState.waiting);
        }
        _generating = true;

        // Checked here rather than at the caller: playing back segments that
        // already have audio needs no model, so refusing earlier would block
        // replaying an episode that is fully generated.
        if (!modelsReady) {
          playbackResult = _PlaybackResult.modelNotReady;
          break;
        }

        if (!await _session.ensureModelLoaded(config)) {
          // `ensureModelLoaded` returns false on a real failure or because an
          // abort (from stop()) completed it. Since stop() sets `_stopped`
          // before calling abort(), a false return while `_stopped` is false
          // is always a genuine model-load failure.
          if (_stopped) break;
          _generating = false;
          if (_wentToBackgroundSince(backgroundCountAtStart)) {
            if (!await _restartSessionAndHold()) break;
            i--;
            continue;
          }
          playbackResult = _PlaybackResult.failed;
          break;
        }
        if (_leaving) {
          _generating = false;
          break;
        }
        // The load may have ended after the app went to the background:
        // hold before synthesizing, keeping the loaded model.
        if (!_foregroundGate.isForeground) {
          _generating = false;
          if (!await _holdForForeground()) break;
          i--;
          continue;
        }

        final synthRefWavPath = TtsRefWavResolver.resolve(
          storedPath: dbRow?.refWavPath,
          fallbackPath: fallbackRefWavPath,
          resolver: resolveRefWavPath,
          acceptedExtensions: config.acceptedReferenceExtensions,
        );

        // For Irodori, the segment's memo becomes the caption (design D8).
        // Newly-generated segments (no DB row) carry no memo yet, so they
        // synthesise caption-less; stored segments regenerated after a memo
        // was written get the caption.
        final irodoriParams = config.irodoriSynthesisParams;
        final caption = TtsEngineConfig.captionFromMemo(config, dbRow?.memo);
        final result = await _session
            .synthesize(
              text: synthText,
              refWavPath: synthRefWavPath,
              caption: caption,
              speakerGuidanceScale: irodoriParams?.speakerGuidanceScale,
              captionGuidanceScale: irodoriParams?.captionGuidanceScale,
              numInferenceSteps: irodoriParams?.numInferenceSteps,
            )
            .whenComplete(() => _generating = false);
        // A null result is either a real synthesis failure or an abort. As
        // with model load, an abort implies `_stopped` is already true, so a
        // null while `_stopped` is false is a genuine synthesis failure.
        if (result == null) {
          if (_stopped) break;
          if (_wentToBackgroundSince(backgroundCountAtStart)) {
            if (!await _restartSessionAndHold()) break;
            i--;
            continue;
          }
          playbackResult = _PlaybackResult.failed;
          break;
        }
        if (_stopped) break;

        final wavBytes = WavWriter.toBytes(
          audio: result.audio!,
          sampleRate: result.sampleRate,
        );

        textOffset = segments[i].offset;
        textLength = segments[i].length;

        // Store in DB
        if (dbRow != null) {
          await _repository.updateSegmentAudio(
            episodeId,
            i,
            wavBytes,
            result.audio!.length,
          );
        } else {
          await _repository.insertSegment(
            episodeId: episodeId,
            segmentIndex: i,
            text: synthText,
            textOffset: textOffset,
            textLength: textLength,
            audioData: wavBytes,
            sampleCount: result.audio!.length,
          );
        }

        audioData = wavBytes;
        generatedSoFar++;
        _read(ttsGenerationProgressProvider.notifier).set(
          TtsGenerationProgress(
            current: generatedSoFar,
            total: totalToGenerate,
          ),
        );
      }

      // Write to temp file
      final episodeMark = _episodeNumber == 0 ? '' : '${_episodeNumber}_';
      final filePath = '$tempDirPath/tts_streaming_$episodeMark$i.wav';
      final file = File(filePath);
      await file.writeAsBytes(audioData);
      _writtenFiles.add(filePath);

      if (_leaving) break;

      // Held here, not inside the player: a pause between segments has no
      // sounding segment to pause.
      await _waitWhilePaused();
      if (_leaving) break;

      _hasSounded = true;
      _resumeOffset = segments[i].offset;

      // Update highlight
      _read(
        ttsHighlightRangeProvider.notifier,
      ).set(TextRange(start: textOffset, end: textOffset + textLength));

      _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.playing);

      // "Last" means nothing audible follows, not merely the final index: a
      // trailing skipped segment never plays, so treating this one as
      // intermediate would pause the player instead of letting the output
      // buffer drain, clipping its tail.
      final isLast = !_hasPlayableSegmentAfter(
        i,
        segments.length,
        dbSegmentMap,
      );
      _soundingTime.start();
      await _segmentPlayer.playSegment(filePath, isLast: isLast);
      _soundingTime.stop();

      if (_leaving) break;
    }

    return playbackResult;
  }

  /// Whether any segment after [index] can still be played.
  ///
  /// Only known skips are excluded. A segment the dictionary will empty is
  /// not detectable without applying the dictionary to it, so it can still
  /// make this return true — a bounded imprecision that at worst restores
  /// the old behaviour for that one case.
  bool _hasPlayableSegmentAfter(
    int index,
    int segmentCount,
    Map<int, TtsSegmentSummary> dbSegmentMap,
  ) {
    for (var j = index + 1; j < segmentCount; j++) {
      if (dbSegmentMap[j]?.skip ?? false) continue;
      return true;
    }
    return false;
  }

  /// Persists a segment whose synthesis input turned out blank as skipped,
  /// so later runs recognise it without re-deriving the emptiness and the
  /// episode can still reach "completed".
  Future<void> _recordBlankSegmentAsSkipped({
    required int episodeId,
    required int segmentIndex,
    required TtsSegmentSummary? dbRow,
    required String text,
    required TextSegment segment,
  }) async {
    if (dbRow != null) {
      await _repository.updateSegmentSkip(episodeId, segmentIndex, true);
      return;
    }
    await _repository.insertSegment(
      episodeId: episodeId,
      segmentIndex: segmentIndex,
      text: text,
      textOffset: segment.offset,
      textLength: segment.length,
      skip: true,
    );
  }

  bool _wentToBackgroundSince(int backgroundCount) =>
      !_foregroundGate.isForeground ||
      _foregroundGate.backgroundCount != backgroundCount;

  /// Pauses the loop until the reader resumes with the app in front.
  /// Returns false when the run was stopped instead.
  Future<bool> _holdForForeground() async {
    _paused = true;
    _gapInterrupted = false;
    _heldForForeground = true;
    _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.paused);
    await _waitWhilePaused();
    return !_leaving;
  }

  /// A load or synthesis failed after the app went to the background, which
  /// may be what made it fail. Not reported: the session is replaced and the
  /// segment is tried again after the reader resumes in front.
  Future<bool> _restartSessionAndHold() async {
    _log.info('Synthesis cut off by the background; retrying on resume');
    final old = _session;
    _session = TtsSession(isolate: _isolateFactory());
    await old.dispose();
    if (_leaving) return false;
    return _holdForForeground();
  }

  Future<void> _waitWhilePaused() async {
    while (_paused && !_leaving) {
      final signal = _resumeSignal ??= Completer<void>();
      await signal.future;
    }
  }

  void _releaseWaiters() {
    final signal = _resumeSignal;
    _resumeSignal = null;
    if (signal != null && !signal.isCompleted) signal.complete();
  }

  Future<void> pause() async {
    if (_stopped) return;
    _paused = true;
    _gapInterrupted = false;
    _soundingTime.stop();
    // Before the player is waited for: a resume or a stop may come meanwhile,
    // and what it announces is newer.
    _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.paused);
    await _segmentPlayer.pause();
  }

  /// Reads at [speed] from here on, whatever the playback is doing.
  Future<void> setSpeed(double speed) => _segmentPlayer.setSpeed(speed);

  Future<void> resume() async {
    if (_stopped) return;
    _gapInterrupted = false;
    if (_heldForForeground) {
      if (!_foregroundGate.isForeground) return;
      _heldForForeground = false;
    }
    _paused = false;
    _read(
      ttsPlaybackStateProvider.notifier,
    ).set(_generating ? TtsPlaybackState.waiting : TtsPlaybackState.playing);
    // Only a segment cut off mid-way is continued by the player; otherwise
    // the loop starts the next one, and resuming the player would sound the
    // finished segment again.
    if (_segmentPlayer.isMidSegment) {
      _soundingTime.start();
      await _segmentPlayer.resume();
    } else {
      _segmentPlayer.clearPauseRequest();
    }
    _releaseWaiters();
  }

  /// While a segment sounds, the player pauses itself and the segment player
  /// reports it, and pausing the player here would keep it from resuming
  /// after a call. Otherwise nothing sounds, and the next segment is held.
  void _onSystemAudioEvent(SystemAudioEvent event) {
    if (_stopped) return;
    switch (event) {
      case SystemAudioEvent.interruptionBegan:
        if (_segmentPlayer.isMidSegment) return;
        final wasPaused = _paused;
        _holdBetweenSegments();
        if (!wasPaused) _gapInterrupted = true;
      case SystemAudioEvent.interruptionEndedMayResume:
        if (_gapInterrupted) unawaited(resume());
      case SystemAudioEvent.interruptionEnded:
        _gapInterrupted = false;
      case SystemAudioEvent.outputLost:
        _gapInterrupted = false;
        if (!_segmentPlayer.isMidSegment) _holdBetweenSegments();
    }
  }

  void _holdBetweenSegments() {
    _segmentPlayer.holdNextSegment();
    _onSystemPause();
  }

  /// The system paused the player (a call, unplugged headphones) or it
  /// could not start. Held like a reader's pause, so the reader can resume.
  void _onSystemPause() {
    if (_stopped) return;
    _paused = true;
    _soundingTime.stop();
    _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.paused);
  }

  /// The system let a segment it paused play on.
  void _onSystemResume() {
    if (_stopped) return;
    _paused = false;
    _soundingTime.start();
    _releaseWaiters();
    _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.playing);
  }

  Future<void> stop() async {
    if (_stopped) return;
    final released = release();

    // Before anything is awaited: releasing the worker takes time, and an
    // episode opened meanwhile must not be shown with this one's sentence.
    _read(ttsHighlightRangeProvider.notifier).set(null);

    await released;
    _read(ttsPlaybackStateProvider.notifier).set(TtsPlaybackState.stopped);
    _read(ttsHighlightRangeProvider.notifier).set(null);
    _read(
      ttsGenerationProgressProvider.notifier,
    ).set(TtsGenerationProgress.zero);
  }

  /// Ends playback and frees what it holds without announcing anything, for
  /// when the providers it would announce to are going away.
  Future<void> release() async {
    if (_stopped) return;
    _stopped = true;
    _releaseWaiters();

    // Abort any in-progress synthesis so the worker Isolate becomes responsive
    if (!_session.disposed) _session.abort();

    try {
      // Stop playback (skips any pending buffer-drain delay).
      await _segmentPlayer.stop();
      await _segmentPlayer.dispose();

      // Clean up isolate via the session.
      await _session.dispose();
    } catch (e, st) {
      // E.g. DB closed by concurrent finally block, or audio player failing
      // to release device resources. The caller goes on; we just want the
      // failure observable.
      _log.warning('Error while releasing the playback', e, st);
    }
    await _cleanupFiles();
  }

  Future<void> _cleanupFiles() async {
    for (final path in List.of(_writtenFiles)) {
      final file = File(path);
      try {
        if (await file.exists()) await file.delete();
        _writtenFiles.remove(path);
      } on FileSystemException catch (e) {
        // Windows does not delete the file the player still holds. It stays
        // listed, for the cleanup after the next episode or the player's end.
        _log.fine('Left a temporary file for later: $e');
      }
    }
  }
}
