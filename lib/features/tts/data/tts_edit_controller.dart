import 'dart:async';
import 'dart:io';

import 'segment_player.dart';
import 'text_segmenter.dart';
import 'tts_audio_repository.dart';
import 'tts_dictionary_repository.dart';
import 'tts_edit_segment.dart';
import 'tts_episode_generator.dart';
import 'tts_isolate.dart';
import 'tts_playback_controller.dart';
import 'tts_session.dart';
import '../domain/tts_engine_config.dart';

class TtsEditController {
  TtsEditController({
    required TtsIsolate ttsIsolate,
    required TtsAudioPlayer audioPlayer,
    required TtsAudioRepository repository,
    required this.tempDirPath,
    TtsIsolate Function()? ttsIsolateFactory,
    TtsDictionaryRepository? dictionaryRepository,
    TtsSession? session,
    SegmentPlayer? segmentPlayer,
    TextSegmenter? textSegmenter,
  }) : _repository = repository,
       _ttsIsolateFactory = ttsIsolateFactory ?? TtsIsolate.new,
       _dictionaryRepository = dictionaryRepository,
       _generator = TtsEpisodeGenerator(
         session: session ?? TtsSession(isolate: ttsIsolate),
         repository: repository,
         dictionaryRepository: dictionaryRepository,
         textSegmenter: textSegmenter ?? const TextSegmenter(),
       ),
       _segmentPlayer =
           segmentPlayer ??
           // Edit-screen previews always treat each segment as the last one
           // (no follow-up play()), so default drain to zero — the WASAPI
           // tail concern only applies to back-to-back segment playback.
           SegmentPlayer(player: audioPlayer, bufferDrainDelay: Duration.zero);

  /// Loads and generates the sentences, as the bulk generation screen does.
  final TtsEpisodeGenerator _generator;
  final SegmentPlayer _segmentPlayer;
  final TtsIsolate Function() _ttsIsolateFactory;
  final TtsAudioRepository _repository;
  final TtsDictionaryRepository? _dictionaryRepository;
  final String tempDirPath;

  List<TtsEditSegment> get segments => _segments;
  List<TtsEditSegment> get _segments => _generator.segments;

  bool get modelLoaded => _generator.session.modelLoaded;

  /// Ends playback. Generation has its own flag in [_generator].
  bool _playbackStopped = false;

  /// The exit of the workers cancelled so far. A cancelled generation ends
  /// only after it, since the screen then offers the next one, whose model
  /// must not load beside the old.
  Future<void> _workerExit = Future.value();
  bool _stripTextTags = false;
  final _writtenFiles = <String>[];

  void Function(int segmentIndex)? onSegmentGenerated;
  void Function(int current, int total)? onProgress;

  /// Called when a segment fails to synthesize. The argument is the native
  /// engine's explanation, or `null` when the failure carried none.
  void Function(String? reason)? onSynthesisFailed;

  /// [stripTextTags] takes the tag brackets out of the text made from the
  /// novel, for an engine that reads tags in the text
  /// ([TtsEngineConfig.stripsTextTags]); a reset restores the text the same
  /// way.
  Future<void> loadSegments({
    required String text,
    required String fileName,
    required int sampleRate,
    bool stripTextTags = false,
  }) {
    _stripTextTags = stripTextTags;
    return _generator.load(
      text: text,
      fileName: fileName,
      sampleRate: sampleRate,
      stripTextTags: stripTextTags,
    );
  }

  /// The dictionary's entries, longest surface first; none without a
  /// dictionary.
  Future<List<TtsDictionaryEntry>> _dictionaryEntries() async =>
      await _dictionaryRepository?.getEntriesSortedByLength() ?? const [];

  Future<void> updateSegmentText(int segmentIndex, String newText) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    segment.text = newText;

    final episodeId = await _generator.ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentText(episodeId, segmentIndex, newText);
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: segmentIndex,
        text: newText,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
      );
      segment.dbRecordExists = true;
    }
    segment.hasAudio = false;
    await _generator.updateEpisodeStatus();
  }

  Future<void> updateSegmentRefWavPath(
    int segmentIndex,
    String? refWavPath,
  ) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    segment.refWavPath = refWavPath;

    final episodeId = await _generator.ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentRefWavPath(
        episodeId,
        segmentIndex,
        refWavPath,
      );
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: segmentIndex,
        text: segment.text,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
        refWavPath: refWavPath,
      );
      segment.dbRecordExists = true;
    }
  }

  Future<void> updateSegmentMemo(int segmentIndex, String? memo) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    segment.memo = memo;

    final episodeId = await _generator.ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentMemo(episodeId, segmentIndex, memo);
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: segmentIndex,
        text: segment.text,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
      );
      segment.dbRecordExists = true;
      await _repository.updateSegmentMemo(episodeId, segmentIndex, memo);
    }
  }

  /// Marks a segment as excluded from generation, playback and export.
  ///
  /// Deliberately keeps any generated audio: the toggle sits on the status
  /// icon, so a misclick must not cost a regeneration. That means audio
  /// presence can no longer stand in for the skip decision — every consumer
  /// reads [TtsEditSegment.skip] explicitly.
  Future<void> setSegmentSkip(int segmentIndex, bool skip) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    if (segment.skip == skip) return;
    segment.skip = skip;

    final episodeId = await _generator.ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentSkip(episodeId, segmentIndex, skip);
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
        segmentIndex: segmentIndex,
        text: segment.text,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
        refWavPath: segment.refWavPath,
        skip: skip,
      );
      segment.dbRecordExists = true;
    }

    // Skipping can be what finally satisfies an episode, and un-skipping can
    // undo that. Without this the file browser's completion mark would go
    // stale until some unrelated generation or reset happened to run.
    await _generator.updateEpisodeStatus();
  }

  /// [resolveRefWavPath] maps a stored reference file name to its full path,
  /// exactly as in [generateAllUngenerated]. Segments store a bare file name,
  /// so synthesis fails without it — the two paths must stay symmetric.
  Future<bool> generateSegment({
    required int segmentIndex,
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
  }) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return false;
    final outcome = await _generator.generateSegment(
      segmentIndex: segmentIndex,
      config: config,
      resolveRefWavPath: resolveRefWavPath,
      onSegmentGenerated: onSegmentGenerated,
    );
    await _workerExit;
    _reportFailure(outcome);
    return outcome is TtsGenerationCompleted;
  }

  /// Generates every segment without audio that is not skipped, then brings
  /// the episode's status in line with what is stored, however the run ended.
  Future<void> generateAllUngenerated({
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    void Function(int segmentIndex)? onSegmentStart,
  }) async {
    final outcome = await _generator.generateAll(
      config: config,
      resolveRefWavPath: resolveRefWavPath,
      onSegmentStart: onSegmentStart,
      onSegmentGenerated: onSegmentGenerated,
      onProgress: onProgress,
    );
    await _workerExit;
    _reportFailure(outcome);
  }

  /// The localized headline belongs to the widget layer; this reports only
  /// the cause, which the engine produces in English at runtime. A deliberate
  /// cancel is not a failure.
  void _reportFailure(TtsGenerationOutcome outcome) {
    if (outcome is TtsGenerationFailed) onSynthesisFailed?.call(outcome.reason);
  }

  /// Plays one segment's audio. Pressing preview is a fresh intent, so an
  /// earlier [stopPlayback] does not suppress it — [stopPlayback] is
  /// deliberately non-terminal.
  ///
  /// A skipped segment is refused even though it may still hold audio. The
  /// dialog disables the button for such rows, but the rule that audio
  /// presence is never the skip decision holds at this boundary too.
  Future<void> playSegment(int segmentIndex) {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) {
      return Future.value();
    }
    if (_segments[segmentIndex].skip) return Future.value();
    _playbackStopped = false;
    return _playSegment(segmentIndex);
  }

  Future<void> _playSegment(int segmentIndex) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;
    final episodeId = _generator.episodeId;
    if (!_segments[segmentIndex].hasAudio || episodeId == null) return;

    final segmentData = await _repository.getSegmentByIndex(
      episodeId,
      segmentIndex,
    );
    final audioData = segmentData.audioData;
    if (audioData == null) return;

    final filePath = '$tempDirPath/tts_edit_preview_$segmentIndex.wav';
    await File(filePath).writeAsBytes(audioData);
    _writtenFiles.add(filePath);

    // A stop can land during the read and the write above. The player holds
    // nothing yet, so its interrupt has nothing to cut — starting now would
    // play a segment after the UI has already gone back to idle.
    if (_playbackStopped) return;

    // isLast: false so SegmentPlayer ends with pause() rather than letting the
    // platform's playing flag stay set — required to play another segment next
    // without destroying the underlying player via stop().
    await _segmentPlayer.playSegment(filePath, isLast: false);
  }

  /// Plays every generated segment from [startIndex] to the end, skipping the
  /// ones without audio.
  ///
  /// Returns true when playback reached the end, false when [stopPlayback] (or
  /// teardown) cut it short — the edit dialog returns its playhead to the first
  /// segment only on the former.
  Future<bool> playAll({
    int startIndex = 0,
    void Function(int)? onSegmentStart,
  }) async {
    _playbackStopped = false;
    // Clamped rather than trusted, matching playSegment's own guard: an index
    // below zero would otherwise walk off the front of the list.
    for (var i = startIndex < 0 ? 0 : startIndex; i < _segments.length; i++) {
      if (_playbackStopped) break;
      // A skipped segment may still hold audio, so its presence cannot be
      // the test for whether to play it.
      if (!_segments[i].hasAudio || _segments[i].skip) continue;
      onSegmentStart?.call(i);
      // The private form: a stop mid-run must not be cleared by the next
      // segment the way a fresh preview press clears it.
      await _playSegment(i);
    }
    return !_playbackStopped;
  }

  Future<void> stopPlayback() async {
    _playbackStopped = true;
    // interrupt() (not stop()) so the user can press preview again on the
    // same dialog — terminal stop is reserved for dispose().
    await _segmentPlayer.interrupt();
  }

  Future<void> resetSegment(int segmentIndex) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];

    final episodeId = _generator.episodeId;
    if (segment.dbRecordExists && episodeId != null) {
      await _repository.deleteSegment(episodeId, segmentIndex);
    }

    // Restore to the prepared original, so users always see the TTS-ready
    // text rather than the raw novel text after resetting.
    segment.text = TtsDictionaryRepository.prepareSpeechText(
      await _dictionaryEntries(),
      segment.originalText,
      stripTextTags: _stripTextTags,
    );
    segment.hasAudio = false;
    segment.refWavPath = null;
    segment.memo = null;
    segment.skip = false;
    segment.dbRecordExists = false;

    await _generator.updateEpisodeStatus();
  }

  Future<void> resetAll() async {
    final episodeId = _generator.episodeId;
    if (episodeId != null) {
      // Delete all segments for this episode
      for (var i = 0; i < _segments.length; i++) {
        if (_segments[i].dbRecordExists) {
          await _repository.deleteSegment(episodeId, i);
        }
      }
    }

    // Pre-load dictionary entries once for all resets.
    final dictEntries = await _dictionaryEntries();

    for (final segment in _segments) {
      segment.text = TtsDictionaryRepository.prepareSpeechText(
        dictEntries,
        segment.originalText,
        stripTextTags: _stripTextTags,
      );
      segment.hasAudio = false;
      segment.refWavPath = null;
      segment.memo = null;
      segment.skip = false;
      segment.dbRecordExists = false;
    }

    await _generator.updateEpisodeStatus();
  }

  Future<void> cancel() async {
    _playbackStopped = true;
    _generator.cancel();
    final old = _generator.session;
    // Replaced so a subsequent generateSegment can reload the model.
    _generator.session = TtsSession(isolate: _ttsIsolateFactory());
    _workerExit = Future.wait([_workerExit, old.dispose()]);
    await _workerExit;
  }

  Future<void> dispose() async {
    _playbackStopped = true;
    _generator.cancel();
    await _generator.session.dispose();
    try {
      // Dispose the preview player BEFORE deleting temporary files: on Windows
      // a player still holding a WAV file would block its deletion. This also
      // frees the platform audio player so it does not leak across dialog
      // open/close.
      await _segmentPlayer.dispose();
    } finally {
      // Always clean up temp files, even if the player dispose threw.
      await _cleanupFiles();
    }
  }

  Future<void> _cleanupFiles() async {
    for (final path in _writtenFiles) {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    }
    _writtenFiles.clear();
  }
}
