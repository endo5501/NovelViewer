import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_speed_button.dart';
import 'package:novel_viewer/features/tts/data/tts_toggle.dart';
import 'package:novel_viewer/features/tts/data/tts_audio_repository.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode.dart';
import 'package:novel_viewer/features/app_update/providers/update_providers.dart';
import 'package:novel_viewer/features/tts/presentation/tts_failure_report.dart';
import 'package:novel_viewer/shared/failure/failure_snackbar.dart';
import 'package:novel_viewer/features/tts/presentation/tts_edit_dialog.dart';
import 'package:novel_viewer/features/tts/providers/models_directory_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_database_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_audio_state_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_now_playing_provider.dart';
import 'package:novel_viewer/features/tts/providers/vacuum_lifecycle_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_export_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/shared/database/folder_db_key.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// TTS control buttons (play / pause / stop / speed / edit / export / delete) overlaid
/// on the text viewer. Owns the `(TtsAudioState × TtsPlaybackState)`
/// state-machine switch, the dialogs it launches (TTS edit, delete
/// confirmation) and the notices of a playback that ended. Playback itself
/// belongs to `TtsPlaybackSession`: this bar is replaced whenever the
/// displayed episode changes. It renders nothing while the library location,
/// and with it the models directory, is unknown.
class TtsControlsBar extends ConsumerStatefulWidget {
  const TtsControlsBar({super.key, required this.content});

  final String content;

  @override
  ConsumerState<TtsControlsBar> createState() => _TtsControlsBarState();
}

class _TtsControlsBarState extends ConsumerState<TtsControlsBar>
    with WidgetsBindingObserver {
  TtsPlaybackSession get _session => ref.read(ttsPlaybackSessionProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Mirrors playback on the lock screen and routes its play and pause
    // commands back here through the toggle request.
    ref.read(ttsNowPlayingProvider);
    // Created now so that it follows the open episode from here on.
    ref.read(ttsPlaybackSessionProvider);
    // Toggle playback (Ctrl+T) via the command bus. The bar starts it.
    ref.listenManual(ttsToggleRequestProvider, (prev, next) {
      if (prev != null && next != prev) {
        _onToggleRequest();
      }
    });
    ref.listenManual(ttsPlaybackNoticeProvider, (_, next) {
      if (next != null) _showNotice();
    });
    // One may have been left while no bar was there to show it.
    WidgetsBinding.instance.addPostFrameCallback((_) => _showNotice());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => _showNotice();

  void _onToggleRequest() {
    final selectedFile = ref.read(selectedFileProvider);
    final audio = selectedFile == null
        ? TtsAudioState.none
        : ref.read(ttsAudioStateProvider(selectedFile.path)).value ??
              TtsAudioState.none;
    final playback = ref.read(ttsPlaybackStateProvider);
    // Pausing and resuming are the session's, which is always there.
    if (resolveTtsToggle(audio, playback) == TtsToggleResolution.start) {
      _startPlayback();
    }
  }

  Future<void> _startPlayback() => _session.start(widget.content);

  /// Tells the reader why playback ended, once. While the app is out of
  /// sight the notice is kept for when they come back.
  void _showNotice() {
    if (!mounted) return;
    switch (WidgetsBinding.instance.lifecycleState) {
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        return;
      // Inactive is a desktop window without the focus, still in sight.
      case null || AppLifecycleState.resumed || AppLifecycleState.inactive:
    }
    final notice = ref.read(ttsPlaybackNoticeProvider);
    if (notice == null) return;
    ref.read(ttsPlaybackNoticeProvider.notifier).clear();
    final l10n = AppLocalizations.of(context)!;
    switch (notice) {
      case TtsPlaybackModelNotReady():
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(l10n.tts_modelNeedsRedownload)));
      case TtsPlaybackNextIncomplete():
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.tts_nextEpisodeIncomplete(notice.episode)),
          ),
        );
      case TtsPlaybackFailed():
        showFailureSnackBar(
          context,
          buildTtsFailureReport(
            headline: l10n.textViewer_ttsGenerationFailed,
            reason: notice.reason,
            engine: notice.engine,
            modelDir: notice.modelDir,
            appVersion: ref.read(appVersionLabelProvider),
            fileName: notice.fileName,
          ),
        );
    }
  }

  /// Looks up the episode for the currently selected file and runs [action]
  /// with the repository and episode. Returns null if no directory/file is
  /// selected or no episode exists.
  Future<T?> _withEpisodeRepo<T>(
    Future<T?> Function(TtsAudioRepository repo, TtsEpisode episode) action,
  ) async {
    final folderPath = ref.read(currentDirectoryProvider);
    final fileName = ref.read(selectedFileProvider)?.name;
    if (folderPath == null || fileName == null) return null;

    final db = ref.read(ttsAudioDatabaseProvider(folderDbKey(folderPath)));
    final lifecycle = ref.read(vacuumLifecycleProvider);
    final repo = TtsAudioRepository(
      db,
      onEpisodeDeleted: () => lifecycle.markDirty(folderPath),
    );
    final episode = await repo.findEpisodeByFileName(fileName);
    if (episode == null) return null;
    return action(repo, episode);
  }

  Future<void> _deleteAudio() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = AppLocalizations.of(ctx)!;
        return AlertDialog(
          title: Text(l10n.textViewer_deleteAudioTitle),
          content: Text(l10n.textViewer_deleteAudioConfirmation),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(l10n.common_cancelButton),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(l10n.common_deleteButton),
            ),
          ],
        );
      },
    );
    if (!mounted || confirm != true) return;

    await _withEpisodeRepo((repo, episode) async {
      await repo.deleteEpisode(episode.id);
      return null;
    });

    if (!mounted) return;
    final selectedPath = ref.read(selectedFileProvider)?.path;
    if (selectedPath != null) {
      ref.invalidate(ttsAudioStateProvider(selectedPath));
    }
    invalidateEpisodeListings(ref.invalidate);
  }

  Future<void> _exportAudio() async {
    final fileName = ref.read(selectedFileProvider)?.name;
    if (fileName == null) return;

    try {
      final exported = await _withEpisodeRepo((repo, episode) async {
        return exportEpisodeToMp3(
          stateNotifier: ref.read(ttsExportStateProvider.notifier),
          progressNotifier: ref.read(ttsExportProgressProvider.notifier),
          repository: repo,
          episodeId: episode.id,
          episodeFileName: fileName,
          sampleRate: episode.sampleRate,
        );
      });

      if (!mounted || exported != true) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.textViewer_exportCompleted,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.textViewer_exportError(e.toString()),
          ),
        ),
      );
    }
  }

  Future<void> _openEditDialog() async {
    final folderPath = ref.read(currentDirectoryProvider);
    final fileName = ref.read(selectedFileProvider)?.name;
    if (folderPath == null || fileName == null) return;

    await TtsEditDialog.show(
      context,
      folderPath: folderPath,
      fileName: fileName,
      content: widget.content,
    );

    // Refresh audio state and file browser TTS icons after dialog closes
    if (mounted) {
      invalidateEpisodeListings(ref.invalidate);
      final selectedPath = ref.read(selectedFileProvider)?.path;
      if (selectedPath != null) {
        ref.invalidate(ttsAudioStateProvider(selectedPath));
      }
    }
  }

  static const _waitingSpinner = Padding(
    padding: EdgeInsets.only(right: 8),
    child: SizedBox(
      width: 20,
      height: 20,
      child: CircularProgressIndicator(strokeWidth: 2),
    ),
  );

  /// Gives way to the buttons where the viewer is narrow.
  Widget _buildGenerationProgress() {
    final progress = ref.watch(ttsGenerationProgressProvider);
    final fraction = progress.total > 0
        ? progress.current / progress.total
        : 0.0;
    return Flexible(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 120),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            LinearProgressIndicator(value: fraction),
            const SizedBox(height: 2),
            Text(
              AppLocalizations.of(context)!.textViewer_generationProgressFormat(
                progress.current,
                progress.total,
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  FloatingActionButton _editButton() {
    return FloatingActionButton.small(
      onPressed: _openEditDialog,
      tooltip: AppLocalizations.of(context)!.textViewer_editTtsTooltip,
      child: const Icon(Icons.edit_note),
    );
  }

  FloatingActionButton _generateButton() {
    return FloatingActionButton.small(
      onPressed: _startPlayback,
      tooltip: AppLocalizations.of(context)!.textViewer_generateTtsTooltip,
      child: const Icon(Icons.record_voice_over),
    );
  }

  FloatingActionButton _playButton() {
    return FloatingActionButton.small(
      onPressed: _startPlayback,
      tooltip: AppLocalizations.of(context)!.textViewer_playTooltip,
      child: const Icon(Icons.play_arrow),
    );
  }

  FloatingActionButton _pauseButton() {
    return FloatingActionButton.small(
      onPressed: () => _session.pause(),
      tooltip: AppLocalizations.of(context)!.textViewer_pauseTooltip,
      child: const Icon(Icons.pause),
    );
  }

  FloatingActionButton _resumeButton() {
    return FloatingActionButton.small(
      onPressed: () => _session.resume(),
      tooltip: AppLocalizations.of(context)!.textViewer_resumeTooltip,
      child: const Icon(Icons.play_arrow),
    );
  }

  FloatingActionButton _stopButton() {
    return FloatingActionButton.small(
      onPressed: () => _session.stop(),
      tooltip: AppLocalizations.of(context)!.textViewer_stopTooltip,
      child: const Icon(Icons.stop),
    );
  }

  FloatingActionButton _cancelButton() {
    return FloatingActionButton.small(
      onPressed: () => _session.stop(),
      tooltip: AppLocalizations.of(context)!.textViewer_cancelTooltip,
      child: const Icon(Icons.close),
    );
  }

  FloatingActionButton _deleteButton() {
    return FloatingActionButton.small(
      onPressed: _deleteAudio,
      tooltip: AppLocalizations.of(context)!.textViewer_deleteAudioTooltip,
      child: const Icon(Icons.delete_outline),
    );
  }

  Widget _exportButtonOrProgress() {
    final exportState = ref.watch(ttsExportStateProvider);
    if (exportState != TtsExportState.exporting) {
      return FloatingActionButton.small(
        onPressed: _exportAudio,
        tooltip: AppLocalizations.of(context)!.textViewer_exportMp3Tooltip,
        child: const Icon(Icons.download),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: SizedBox(
        width: 20,
        height: 20,
        child: Consumer(
          builder: (context, ref, _) {
            final progress = ref.watch(ttsExportProgressProvider);
            return CircularProgressIndicator(
              value: progress.total > 0
                  ? progress.current / progress.total
                  : null,
              strokeWidth: 2,
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(modelsDirectoryPathProvider) == null) {
      return const SizedBox.shrink();
    }

    final selectedFile = ref.watch(selectedFileProvider);
    final audioStateAsync = selectedFile == null
        ? const AsyncValue<TtsAudioState>.data(TtsAudioState.none)
        : ref.watch(ttsAudioStateProvider(selectedFile.path));
    final audioState = audioStateAsync.value ?? TtsAudioState.none;
    final playbackState = ref.watch(ttsPlaybackStateProvider);

    return _buildButtons(audioState, playbackState);
  }

  Widget _buildButtons(TtsAudioState audio, TtsPlaybackState playback) {
    return switch ((audio, playback)) {
      (TtsAudioState.none, _) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [_editButton(), const SizedBox(width: 8), _generateButton()],
      ),
      (TtsAudioState.generating, TtsPlaybackState.stopped) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildGenerationProgress(),
          const SizedBox(width: 8),
          _cancelButton(),
        ],
      ),
      (TtsAudioState.generating, TtsPlaybackState.playing) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildGenerationProgress(),
          const SizedBox(width: 8),
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _pauseButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.generating, TtsPlaybackState.waiting) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _waitingSpinner,
          _buildGenerationProgress(),
          const SizedBox(width: 8),
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _pauseButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.generating, TtsPlaybackState.paused) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildGenerationProgress(),
          const SizedBox(width: 8),
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _resumeButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.ready, TtsPlaybackState.playing) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _pauseButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.ready, TtsPlaybackState.waiting) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _waitingSpinner,
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _pauseButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.ready, TtsPlaybackState.paused) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const TtsSpeedButton(),
          const SizedBox(width: 8),
          _resumeButton(),
          const SizedBox(width: 8),
          _stopButton(),
        ],
      ),
      (TtsAudioState.ready, TtsPlaybackState.stopped) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _editButton(),
          const SizedBox(width: 8),
          _playButton(),
          const SizedBox(width: 8),
          // Absent, not disabled, where MP3 export is unsupported (iOS: the
          // LAME encoder has no iOS build), so the encoder is never loaded.
          if (ref.watch(ttsAudioExportSupportedProvider)) ...[
            _exportButtonOrProgress(),
            const SizedBox(width: 8),
          ],
          _deleteButton(),
        ],
      ),
    };
  }
}
