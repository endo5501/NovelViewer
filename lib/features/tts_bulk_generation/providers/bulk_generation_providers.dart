import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../shared/database/folder_db_key.dart';
import '../../../shared/providers/platform_capabilities_provider.dart';
import '../../file_browser/providers/file_browser_providers.dart';
import '../../reading_context/providers/reading_context_providers.dart';
import '../../reading_progress/providers/reading_progress_providers.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../../tts/data/tts_dictionary_repository.dart';
import '../../tts/data/tts_isolate.dart';
import '../../tts/data/tts_session.dart';
import '../../tts/domain/tts_engine_config.dart';
import '../../tts/providers/synthesis_foreground_gate_provider.dart';
import '../../tts/providers/tts_audio_database_provider.dart';
import '../../tts/providers/tts_audio_state_provider.dart';
import '../../tts/providers/tts_model_readiness_provider.dart';
import '../../tts/providers/tts_playback_providers.dart';
import '../../tts/providers/tts_settings_providers.dart';
import '../../tts/providers/text_segmenter_provider.dart';
import '../../tts/providers/vacuum_lifecycle_provider.dart';
import '../data/bulk_episode_loader.dart';
import '../data/bulk_generator.dart';
import '../data/sleep_inhibitor.dart';
import '../data/tts_multi_episode_runner.dart';
import '../domain/bulk_episode.dart';

/// Whether a bulk run is going on, during which read-aloud does not start.
final bulkGenerationRunningProvider =
    NotifierProvider<BulkGenerationRunningNotifier, bool>(
      BulkGenerationRunningNotifier.new,
    );

class BulkGenerationRunningNotifier extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool value) => state = value;
}

final sleepInhibitorProvider = Provider<SleepInhibitor>(
  (ref) => sleepInhibitorFor(
    ref.watch(platformCapabilitiesProvider).sleepInhibition,
  ),
);

/// Makes the engine session of a bulk run.
final bulkSessionFactoryProvider = Provider<TtsSession Function()>(
  (ref) =>
      () => TtsSession(isolate: TtsIsolate()),
);

/// Makes the generator for one novel folder.
typedef BulkGeneratorFactory =
    BulkGenerator Function({required String folderPath});

final bulkGeneratorFactoryProvider = Provider<BulkGeneratorFactory>(
  (ref) =>
      ({required folderPath}) => _NovelBulkGenerator(ref, folderPath),
);

class _NovelBulkGenerator implements BulkGenerator {
  _NovelBulkGenerator(this._ref, this._folderPath) {
    // Watching from now on, so that a move to the background just before a
    // run starts is not missed.
    _ref.read(synthesisForegroundGateProvider);
  }

  final Ref _ref;
  final String _folderPath;
  TtsMultiEpisodeRunner? _runner;

  String get _folderKey => folderDbKey(_folderPath);

  TtsAudioRepository get _repository {
    final lifecycle = _ref.read(vacuumLifecycleProvider);
    return TtsAudioRepository(
      _ref.read(ttsAudioDatabaseProvider(_folderKey)),
      onEpisodeDeleted: () => lifecycle.markDirty(_folderPath),
    );
  }

  TtsEngineConfig get _config => TtsEngineConfig.resolveFromReader(
    <T>(provider) => _ref.read(provider),
    _ref.read(ttsEngineTypeProvider),
  );

  @override
  Future<List<BulkEpisode>> loadEpisodes() => loadBulkEpisodes(
    folderPath: _folderPath,
    repository: _repository,
    segmenter: _ref.read(textSegmenterProvider),
  );

  @override
  Future<BulkEpisode?> loadEpisode(String fileName) => loadBulkEpisode(
    folderPath: _folderPath,
    fileName: fileName,
    repository: _repository,
    segmenter: _ref.read(textSegmenterProvider),
  );

  @override
  Future<String?> currentEpisode() async {
    final open = _ref.read(selectedFileProvider);
    if (open != null && p.equals(p.dirname(open.path), _folderPath)) {
      return open.name;
    }
    final progress = await _ref
        .read(readingProgressRepositoryProvider)
        .findByNovelId(p.basename(_folderPath));
    return progress?.fileName;
  }

  @override
  BulkStartBlock? get startBlock {
    if (_ref.read(activeStreamingFileProvider) != null ||
        _ref.read(ttsPlaybackStateProvider) != TtsPlaybackState.stopped) {
      return BulkStartBlock.speaking;
    }
    final engine = _ref.read(ttsEngineTypeProvider);
    if (_config.modelDir.isEmpty ||
        _ref.read(ttsModelReadinessProvider(engine)) !=
            TtsModelReadiness.ready) {
      return BulkStartBlock.modelNotReady;
    }
    return null;
  }

  @override
  Future<BulkOutcome> run(
    List<BulkTarget> targets, {
    required void Function(BulkProgress progress) onProgress,
    required void Function(String fileName) onEpisodeDone,
  }) async {
    if (_ref.read(bulkGenerationRunningProvider)) {
      throw StateError('A bulk run is already going on');
    }
    final running = _ref.read(bulkGenerationRunningProvider.notifier)
      ..set(true);
    try {
      final runner = _runner = TtsMultiEpisodeRunner(
        repository: _repository,
        dictionaryRepository: TtsDictionaryRepository(
          _ref.read(ttsDictionaryDatabaseProvider(_folderKey)),
        ),
        segmenter: _ref.read(textSegmenterProvider),
        sessionFactory: _ref.read(bulkSessionFactoryProvider),
        foregroundGate: _ref.read(synthesisForegroundGateProvider),
        sleepInhibitor: _ref.read(sleepInhibitorProvider),
      );
      return await runner.run(
        targets: targets,
        config: _config,
        resolveRefWavPath: _ref
            .read(voiceReferenceServiceProvider)
            ?.resolveVoiceFilePath,
        onProgress: onProgress,
        onEpisodeDone: (fileName) {
          _ref.invalidate(ttsAudioStateProvider(p.join(_folderPath, fileName)));
          invalidateEpisodeListings(_ref.invalidate);
          onEpisodeDone(fileName);
        },
      );
    } finally {
      _runner = null;
      running.set(false);
    }
  }

  @override
  void cancel() => _runner?.cancel();
}
