import '../../../shared/utils/content_hash.dart';
import '../domain/tts_engine_config.dart';
import '../domain/tts_episode_status.dart';
import '../domain/tts_ref_wav_resolver.dart';
import '../domain/tts_segment_summary.dart';
import 'text_segmenter.dart';
import 'tts_audio_repository.dart';
import 'tts_dictionary_repository.dart';
import 'tts_edit_segment.dart';
import 'tts_session.dart';
import 'wav_writer.dart';

/// How a generation ended.
sealed class TtsGenerationOutcome {
  const TtsGenerationOutcome();
}

/// Everything asked for has audio, or was skipped for having no text.
class TtsGenerationCompleted extends TtsGenerationOutcome {
  const TtsGenerationCompleted();
}

/// [TtsEpisodeGenerator.cancel] ended it.
class TtsGenerationCancelled extends TtsGenerationOutcome {
  const TtsGenerationCancelled();
}

enum TtsGenerationFailureKind { modelLoad, synthesis }

class TtsGenerationFailed extends TtsGenerationOutcome {
  const TtsGenerationFailed(this.kind, this.reason);

  final TtsGenerationFailureKind kind;

  /// The native engine's explanation, or null when it gave none.
  final String? reason;
}

/// Generates and stores one episode's sentences, for the edit screen and for
/// bulk generation.
///
/// The [session] belongs to the caller, which disposes it: bulk generation
/// passes the same one for every episode, so the model is loaded once.
class TtsEpisodeGenerator {
  TtsEpisodeGenerator({
    required this.session,
    required TtsAudioRepository repository,
    TtsDictionaryRepository? dictionaryRepository,
    required TextSegmenter textSegmenter,
  }) : _repository = repository,
       _dictionaryRepository = dictionaryRepository,
       _textSegmenter = textSegmenter;

  /// Replaced by the caller when it gives one up.
  TtsSession session;
  final TtsAudioRepository _repository;
  final TtsDictionaryRepository? _dictionaryRepository;
  final TextSegmenter _textSegmenter;

  List<TtsEditSegment> _segments = [];
  List<TtsEditSegment> get segments => _segments;

  int? _episodeId;

  /// The stored episode, or null while nothing of it is stored.
  int? get episodeId => _episodeId;

  String? _fileName;
  String? _textHash;
  int _sampleRate = 24000;
  bool _cancelled = false;

  /// Reads the episode's sentences: those stored, and the rest from [text].
  /// Stores nothing except the text hash an old episode lacks.
  Future<void> load({
    required String text,
    required String fileName,
    required int sampleRate,
    bool stripTextTags = false,
  }) async {
    _sampleRate = sampleRate;
    _fileName = fileName;
    _textHash = computeContentHash(text);

    final originalSegments = _textSegmenter.splitIntoSentences(text);

    final episode = await _repository.findEpisodeByFileName(fileName);
    List<TtsSegmentSummary> dbSegments = [];

    if (episode != null) {
      _episodeId = episode.id;
      dbSegments = await _repository.getSegmentSummaries(episode.id);

      // Backfill text_hash for episodes created before this fix
      if (episode.textHash == null) {
        await _repository.updateEpisodeTextHash(episode.id, _textHash!);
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

  Future<List<TtsDictionaryEntry>> _dictionaryEntries() async =>
      await _dictionaryRepository?.getEntriesSortedByLength() ?? const [];

  /// Generates one segment, whether or not it has audio already.
  Future<TtsGenerationOutcome> generateSegment({
    required int segmentIndex,
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    void Function(int segmentIndex)? onSegmentGenerated,
  }) async {
    // A fresh request: a cancel before it ended earlier work and must not
    // silence this one's failure.
    _cancelled = false;
    final outcome = await _generate(
      segmentIndex,
      config: config,
      resolveRefWavPath: resolveRefWavPath,
      dictEntries: await _dictionaryEntries(),
      onSegmentGenerated: onSegmentGenerated,
    );
    if (outcome is TtsGenerationCompleted) await updateEpisodeStatus();
    return outcome;
  }

  /// Generates every segment without audio that is not skipped, in order,
  /// stopping at the first failure. The episode's status is then brought in
  /// line with what is stored, however the run ended.
  ///
  /// [beforeWork] is awaited before the model load and before each synthesis,
  /// so a caller can hold work back; a [cancel] meanwhile ends the run.
  Future<TtsGenerationOutcome> generateAll({
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    void Function(int segmentIndex)? onSegmentStart,
    void Function(int segmentIndex)? onSegmentGenerated,
    void Function(int current, int total)? onProgress,
    Future<void> Function()? beforeWork,
  }) async {
    _cancelled = false;
    // Skipped segments are excluded whether or not they hold audio: the
    // flag is the decision, the recording is only leftover state.
    final ungenerated = [
      for (var i = 0; i < _segments.length; i++)
        if (!_segments[i].hasAudio && !_segments[i].skip) i,
    ];

    TtsGenerationOutcome outcome = const TtsGenerationCompleted();
    if (ungenerated.isNotEmpty) {
      // Pre-load dictionary entries once to avoid N+1 DB queries in the loop.
      final dictEntries = await _dictionaryEntries();
      for (var n = 0; n < ungenerated.length; n++) {
        if (_cancelled) {
          outcome = const TtsGenerationCancelled();
          break;
        }
        onSegmentStart?.call(ungenerated[n]);
        outcome = await _generate(
          ungenerated[n],
          config: config,
          resolveRefWavPath: resolveRefWavPath,
          dictEntries: dictEntries,
          onSegmentGenerated: onSegmentGenerated,
          beforeWork: beforeWork,
        );
        if (outcome is! TtsGenerationCompleted) break;
        onProgress?.call(n + 1, ungenerated.length);
      }
    }
    await updateEpisodeStatus();
    return outcome;
  }

  Future<TtsGenerationOutcome> _generate(
    int segmentIndex, {
    required TtsEngineConfig config,
    required String Function(String fileName)? resolveRefWavPath,
    required List<TtsDictionaryEntry> dictEntries,
    void Function(int segmentIndex)? onSegmentGenerated,
    Future<void> Function()? beforeWork,
  }) async {
    final segment = _segments[segmentIndex];
    // For new segments, prepare the text before synthesizing and storing.
    // For segments already in DB, use their stored text as-is (already
    // converted, or edited on the edit screen, where a written tag is kept).
    final synthText = !segment.dbRecordExists
        ? TtsDictionaryRepository.prepareSpeechText(
            dictEntries,
            segment.text,
            stripTextTags: config.stripsTextTags,
          )
        : segment.text;

    // A symbol-only line ("――‐") is its own segment, so a no-reading
    // dictionary entry empties it. An empty string fails in the engine, and
    // [generateAll] stops on the first failure — one such line would
    // otherwise abort generation for the whole rest of the episode. Record it
    // as skipped and report success so the run carries on. Checked before
    // the model load so a blank segment never pays for one.
    if (synthText.trim().isEmpty) {
      await _markBlankSegmentSkipped(segmentIndex, segment);
      return const TtsGenerationCompleted();
    }

    await beforeWork?.call();
    if (_cancelled) return const TtsGenerationCancelled();
    if (!await session.ensureModelLoaded(config)) {
      // A load ended by cancel() is not a failure; any other is reported with
      // its reason — a missing native library, an unreadable model — the same
      // way a synthesis failure is.
      if (_cancelled) return const TtsGenerationCancelled();
      return TtsGenerationFailed(
        TtsGenerationFailureKind.modelLoad,
        session.lastModelLoadError,
      );
    }
    if (_cancelled) return const TtsGenerationCancelled();
    await beforeWork?.call();
    if (_cancelled) return const TtsGenerationCancelled();

    // For Irodori, the segment's memo becomes the caption (design D8); for
    // qwen3/piper captionFromMemo returns null so the memo never affects
    // synthesis.
    final irodoriParams = config.irodoriSynthesisParams;
    final result = await session.synthesize(
      text: synthText,
      refWavPath: TtsRefWavResolver.resolve(
        storedPath: segment.refWavPath,
        fallbackPath: config.synthesisFallbackRefWavPath,
        resolver: resolveRefWavPath,
        acceptedExtensions: config.acceptedReferenceExtensions,
      ),
      caption: TtsEngineConfig.captionFromMemo(config, segment.memo),
      speakerGuidanceScale: irodoriParams?.speakerGuidanceScale,
      captionGuidanceScale: irodoriParams?.captionGuidanceScale,
      numInferenceSteps: irodoriParams?.numInferenceSteps,
    );
    if (result == null) {
      // A null result is either a real failure or the abort of a cancel.
      if (_cancelled) return const TtsGenerationCancelled();
      return TtsGenerationFailed(
        TtsGenerationFailureKind.synthesis,
        session.lastSynthesisError,
      );
    }

    final wavBytes = WavWriter.toBytes(
      audio: result.audio!,
      sampleRate: result.sampleRate,
    );

    final episodeId = await ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentAudio(
        episodeId,
        segmentIndex,
        wavBytes,
        result.audio!.length,
      );
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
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
    return const TtsGenerationCompleted();
  }

  /// Persists a segment whose synthesis input turned out blank as skipped.
  ///
  /// Written when generation reaches the segment rather than on [load], so
  /// opening the edit screen stays a pure read and does not conjure an
  /// episode row (design D4).
  Future<void> _markBlankSegmentSkipped(
    int segmentIndex,
    TtsEditSegment segment,
  ) async {
    segment.skip = true;

    final episodeId = await ensureEpisodeExists();

    if (segment.dbRecordExists) {
      await _repository.updateSegmentSkip(episodeId, segmentIndex, true);
    } else {
      await _repository.insertSegment(
        episodeId: episodeId,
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

  /// Ends the generation in flight. The [session] stays usable.
  void cancel() {
    _cancelled = true;
    session.abort();
  }

  Future<int> ensureEpisodeExists() async =>
      _episodeId ??= await _repository.createEpisode(
        fileName: _fileName ?? 'unknown',
        sampleRate: _sampleRate,
        status: TtsEpisodeStatus.partial,
        textHash: _textHash,
      );

  /// Brings the stored status in line with the segments. An episode with no
  /// stored segment is deleted, and one that is not stored is left so.
  Future<void> updateEpisodeStatus() async {
    final episodeId = _episodeId;
    if (episodeId == null) return;

    if (!_segments.any((s) => s.dbRecordExists)) {
      await _repository.deleteEpisode(episodeId);
      _episodeId = null;
      return;
    }
    // A skipped segment is satisfied without audio — by design it never
    // gets any. Requiring audio everywhere would leave every episode
    // containing a skip permanently "partial".
    final allSatisfied = _segments.every((s) => s.hasAudio || s.skip);
    await _repository.updateEpisodeStatus(
      episodeId,
      allSatisfied ? TtsEpisodeStatus.completed : TtsEpisodeStatus.partial,
    );
  }
}
