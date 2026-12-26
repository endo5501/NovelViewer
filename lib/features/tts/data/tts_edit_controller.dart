import 'dart:async';
import 'dart:io';

import '../../../shared/utils/content_hash.dart';
import 'segment_player.dart';
import 'text_segmenter.dart';
import 'tts_audio_repository.dart';
import 'tts_dictionary_repository.dart';
import 'tts_edit_segment.dart';
import 'tts_isolate.dart';
import 'tts_playback_controller.dart';
import 'tts_session.dart';
import 'wav_writer.dart';
import '../domain/tts_engine_config.dart';
import '../domain/tts_episode_status.dart';
import '../domain/tts_ref_wav_resolver.dart';
import '../domain/tts_segment.dart';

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
       _session = session ?? TtsSession(isolate: ttsIsolate),
       _segmentPlayer =
           segmentPlayer ??
           // Edit-screen previews always treat each segment as the last one
           // (no follow-up play()), so default drain to zero — the WASAPI
           // tail concern only applies to back-to-back segment playback.
           SegmentPlayer(player: audioPlayer, bufferDrainDelay: Duration.zero),
       _textSegmenter = textSegmenter ?? const TextSegmenter();

  TtsSession _session;
  final SegmentPlayer _segmentPlayer;
  final TtsIsolate Function() _ttsIsolateFactory;
  final TtsAudioRepository _repository;
  final TtsDictionaryRepository? _dictionaryRepository;
  final String tempDirPath;
  final TextSegmenter _textSegmenter;

  List<TtsEditSegment> _segments = [];
  List<TtsEditSegment> get segments => _segments;

  bool get modelLoaded => _session.modelLoaded;

  bool _cancelled = false;
  int? _episodeId;
  String? _fileName;
  String? _textHash;
  int _sampleRate = 24000;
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
  }) async {
    _sampleRate = sampleRate;
    _stripTextTags = stripTextTags;
    _fileName = fileName;
    _textHash = computeContentHash(text);

    final originalSegments = _textSegmenter.splitIntoSentences(text);

    final episode = await _repository.findEpisodeByFileName(fileName);
    List<TtsSegment> dbSegments = [];

    if (episode != null) {
      _episodeId = episode.id;
      dbSegments = await _repository.getSegments(_episodeId!);

      // Backfill text_hash for episodes created before this fix
      if (episode.textHash == null) {
        await _repository.updateEpisodeTextHash(_episodeId!, _textHash!);
      }
    }

    _segments = TtsEditSegment.mergeSegments(
      originalSegments: originalSegments,
      dbSegments: dbSegments,
    );

    // Prepare ungenerated segments so the edit screen shows the text that
    // will be spoken from the start.
    final entries = await _dictionaryEntries();
    for (final segment in _segments) {
      if (!segment.dbRecordExists) {
        segment.text = TtsDictionaryRepository.prepareSpeechText(
          entries,
          segment.text,
          stripTextTags: stripTextTags,
        );
      }
    }
  }

  /// The dictionary's entries, longest surface first; none without a
  /// dictionary.
  Future<List<TtsDictionaryEntry>> _dictionaryEntries() async =>
      await _dictionaryRepository?.getEntriesSortedByLength() ?? const [];

  Future<void> updateSegmentText(int segmentIndex, String newText) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    segment.text = newText;

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentText(_episodeId!, segmentIndex, newText);
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
        segmentIndex: segmentIndex,
        text: newText,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
      );
      segment.dbRecordExists = true;
    }
    segment.hasAudio = false;
    await _updateEpisodeStatus();
  }

  Future<void> updateSegmentRefWavPath(
    int segmentIndex,
    String? refWavPath,
  ) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];
    segment.refWavPath = refWavPath;

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentRefWavPath(
        _episodeId!,
        segmentIndex,
        refWavPath,
      );
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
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

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentMemo(_episodeId!, segmentIndex, memo);
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
        segmentIndex: segmentIndex,
        text: segment.text,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
      );
      segment.dbRecordExists = true;
      await _repository.updateSegmentMemo(_episodeId!, segmentIndex, memo);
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

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentSkip(_episodeId!, segmentIndex, skip);
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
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
    await _updateEpisodeStatus();
  }

  Future<bool> _ensureModelLoaded(TtsEngineConfig config) async {
    return _session.ensureModelLoaded(config);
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
    // A fresh request: a stopPlayback() or cancel() before it ended earlier
    // work and must not silence this one's failure report.
    _cancelled = false;
    final dict = _dictionaryRepository;
    final entries = dict != null ? await dict.getEntriesSortedByLength() : null;
    final refWavPath = TtsRefWavResolver.resolve(
      storedPath: _segments[segmentIndex].refWavPath,
      fallbackPath: config.synthesisFallbackRefWavPath,
      resolver: resolveRefWavPath,
      acceptedExtensions: config.acceptedReferenceExtensions,
    );
    final success = await _generateSegmentWithEntries(
      segmentIndex: segmentIndex,
      config: config,
      refWavPath: refWavPath,
      dictEntries: entries,
    );
    if (success) await _updateEpisodeStatus();
    return success;
  }

  Future<bool> _generateSegmentWithEntries({
    required int segmentIndex,
    required TtsEngineConfig config,
    String? refWavPath,
    List<TtsDictionaryEntry>? dictEntries,
  }) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return false;

    final segment = _segments[segmentIndex];
    // For new segments, prepare the text before synthesizing and storing.
    // For segments already in DB, use their stored text as-is (already
    // converted, or edited on this screen, where a written tag is kept).
    final synthText = !segment.dbRecordExists
        ? TtsDictionaryRepository.prepareSpeechText(
            dictEntries ?? const [],
            segment.text,
            stripTextTags: config.stripsTextTags,
          )
        : segment.text;

    // A symbol-only line ("――‐") is its own segment, so a no-reading
    // dictionary entry empties it. An empty string fails in the engine, and
    // generateAllUngenerated stops on the first failure — one such line would
    // otherwise abort generation for the whole rest of the episode. Record it
    // as skipped and report success so the run carries on. Checked before
    // the model load so a blank segment never pays for one.
    if (synthText.trim().isEmpty) {
      await _markBlankSegmentSkipped(segmentIndex, segment);
      return true;
    }

    if (!await _ensureModelLoaded(config)) {
      // A load ended by cancel() is not a failure; any other is reported with
      // its reason — a missing native library, an unreadable model — the same
      // way a synthesis failure is, rather than leaving the row silently
      // ungenerated.
      if (!_cancelled) onSynthesisFailed?.call(_session.lastModelLoadError);
      return false;
    }

    // For Irodori, the segment's memo becomes the caption (design D8); for
    // qwen3/piper captionFromMemo returns null so the memo never affects
    // synthesis.
    final result = await _synthesize(synthText, refWavPath, config, segment);
    if (result == null) return false;

    final wavBytes = WavWriter.toBytes(
      audio: result.audio!,
      sampleRate: result.sampleRate,
    );

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentAudio(
        _episodeId!,
        segmentIndex,
        wavBytes,
        result.audio!.length,
      );
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
        segmentIndex: segmentIndex,
        text: synthText,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
        audioData: wavBytes,
        sampleCount: result.audio!.length,
        refWavPath: segment.refWavPath,
      );
      segment.dbRecordExists = true;
    }

    // Keep in-memory text in sync with what was stored to DB.
    segment.text = synthText;
    segment.hasAudio = true;
    onSegmentGenerated?.call(segmentIndex);
    return true;
  }

  /// Persists a segment whose synthesis input turned out blank as skipped.
  ///
  /// Written when generation reaches the segment rather than when the dialog
  /// loads it, so opening the edit screen stays a pure read and does not
  /// conjure an episode row (design D4).
  Future<void> _markBlankSegmentSkipped(
    int segmentIndex,
    TtsEditSegment segment,
  ) async {
    segment.skip = true;

    await _ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentSkip(_episodeId!, segmentIndex, true);
    } else {
      await _repository.insertSegment(
        episodeId: _episodeId!,
        segmentIndex: segmentIndex,
        text: segment.text,
        textOffset: segment.textOffset,
        textLength: segment.textLength,
        refWavPath: segment.refWavPath,
        skip: true,
      );
      segment.dbRecordExists = true;
    }
  }

  /// Generates every segment without audio that is not skipped, then brings
  /// the episode's status in line with what is stored, however the run ended.
  Future<void> generateAllUngenerated({
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    void Function(int segmentIndex)? onSegmentStart,
  }) async {
    await _generateAll(
      config: config,
      resolveRefWavPath: resolveRefWavPath,
      onSegmentStart: onSegmentStart,
    );
    await _updateEpisodeStatus();
  }

  Future<void> _generateAll({
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    required void Function(int segmentIndex)? onSegmentStart,
  }) async {
    _cancelled = false;
    final ungenerated = <int>[];
    for (var i = 0; i < _segments.length; i++) {
      // Skipped segments are excluded whether or not they hold audio: the
      // flag is the decision, the recording is only leftover state.
      if (!_segments[i].hasAudio && !_segments[i].skip) {
        ungenerated.add(i);
      }
    }

    if (ungenerated.isEmpty) return;

    // Pre-load dictionary entries once to avoid N+1 DB queries in the segment loop.
    final dictRepo = _dictionaryRepository;
    final dictEntries = dictRepo != null
        ? await dictRepo.getEntriesSortedByLength()
        : null;

    final globalRefWavPath = config.synthesisFallbackRefWavPath;

    for (var idx = 0; idx < ungenerated.length; idx++) {
      if (_cancelled) break;

      final segmentIndex = ungenerated[idx];
      onSegmentStart?.call(segmentIndex);
      final segment = _segments[segmentIndex];
      final refWavPath = TtsRefWavResolver.resolve(
        storedPath: segment.refWavPath,
        fallbackPath: globalRefWavPath,
        resolver: resolveRefWavPath,
        acceptedExtensions: config.acceptedReferenceExtensions,
      );

      final success = await _generateSegmentWithEntries(
        segmentIndex: segmentIndex,
        config: config,
        refWavPath: refWavPath,
        dictEntries: dictEntries,
      );

      if (!success) break;

      onProgress?.call(idx + 1, ungenerated.length);
    }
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
    _cancelled = false;
    return _playSegment(segmentIndex);
  }

  Future<void> _playSegment(int segmentIndex) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;
    if (!_segments[segmentIndex].hasAudio || _episodeId == null) return;

    final segmentData = await _repository.getSegmentByIndex(
      _episodeId!,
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
    if (_cancelled) return;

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
    _cancelled = false;
    // Clamped rather than trusted, matching playSegment's own guard: an index
    // below zero would otherwise walk off the front of the list.
    for (var i = startIndex < 0 ? 0 : startIndex; i < _segments.length; i++) {
      if (_cancelled) break;
      // A skipped segment may still hold audio, so its presence cannot be
      // the test for whether to play it.
      if (!_segments[i].hasAudio || _segments[i].skip) continue;
      onSegmentStart?.call(i);
      // The private form: a stop mid-run must not be cleared by the next
      // segment the way a fresh preview press clears it.
      await _playSegment(i);
    }
    return !_cancelled;
  }

  Future<void> stopPlayback() async {
    _cancelled = true;
    // interrupt() (not stop()) so the user can press preview again on the
    // same dialog — terminal stop is reserved for dispose().
    await _segmentPlayer.interrupt();
  }

  Future<void> resetSegment(int segmentIndex) async {
    if (segmentIndex < 0 || segmentIndex >= _segments.length) return;

    final segment = _segments[segmentIndex];

    if (segment.dbRecordExists && _episodeId != null) {
      await _repository.deleteSegment(_episodeId!, segmentIndex);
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

    await _updateEpisodeStatus();
  }

  Future<void> resetAll() async {
    if (_episodeId != null) {
      // Delete all segments for this episode
      for (var i = 0; i < _segments.length; i++) {
        if (_segments[i].dbRecordExists) {
          await _repository.deleteSegment(_episodeId!, i);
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

    await _updateEpisodeStatus();
  }

  Future<void> cancel() async {
    _cancelled = true;
    _session.abort();
    await _session.dispose();
    // Replace the session so a subsequent generateSegment can reload the model.
    _session = TtsSession(isolate: _ttsIsolateFactory());
  }

  Future<void> dispose() async {
    _cancelled = true;
    _session.abort();
    await _session.dispose();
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

  Future<void> _updateEpisodeStatus() async {
    if (_episodeId == null) return;

    final hasAnyDbRecord = _segments.any((s) => s.dbRecordExists);
    if (!hasAnyDbRecord) {
      await _repository.deleteEpisode(_episodeId!);
      _episodeId = null;
    } else {
      // A skipped segment is satisfied without audio — by design it never
      // gets any. Requiring audio everywhere would leave every episode
      // containing a skip permanently "partial".
      final allSatisfied = _segments.every((s) => s.hasAudio || s.skip);
      final status = allSatisfied
          ? TtsEpisodeStatus.completed
          : TtsEpisodeStatus.partial;
      await _repository.updateEpisodeStatus(_episodeId!, status);
    }
  }

  Future<void> _ensureEpisodeExists() async {
    if (_episodeId != null) return;

    _episodeId = await _repository.createEpisode(
      fileName: _fileName ?? 'unknown',
      sampleRate: _sampleRate,
      status: TtsEpisodeStatus.partial,
      textHash: _textHash,
    );
  }

  Future<SynthesisResultResponse?> _synthesize(
    String text,
    String? refWavPath,
    TtsEngineConfig config,
    TtsEditSegment segment,
  ) async {
    final irodoriParams = config.irodoriSynthesisParams;
    final result = await _session.synthesize(
      text: text,
      refWavPath: refWavPath,
      caption: TtsEngineConfig.captionFromMemo(config, segment.memo),
      speakerGuidanceScale: irodoriParams?.speakerGuidanceScale,
      captionGuidanceScale: irodoriParams?.captionGuidanceScale,
      numInferenceSteps: irodoriParams?.numInferenceSteps,
    );
    // A null result is either a real failure or the completer resolving from
    // a cancel()'s abort. A deliberate cancel is not a failure - and cancel()
    // has already swapped `_session` for a fresh one by the time this runs,
    // so its reason would be meaningless anyway.
    if (result == null && !_cancelled) {
      // The localized headline belongs to the widget layer; this reports only
      // the cause, which the engine produces in English at runtime.
      onSynthesisFailed?.call(_session.lastSynthesisError);
    }
    return result;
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
