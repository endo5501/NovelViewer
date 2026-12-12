import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

import '../../../shared/layout/shell_layout.dart';
import '../../../shared/providers/layout_providers.dart';
import '../../progress_sync/data/oauth/progress_sync_auth.dart';
import '../data/segment_audio_worker.dart';
import '../data/transfer_control.dart';
import '../data/tts_drive_transfer_service.dart';
import '../domain/episode_transfer_state.dart';
import '../providers/tts_drive_transfer_providers.dart';

/// Opens one novel's audio transfer screen: a dialog on a wide display, a
/// full-screen page on a narrow one (an iPhone).
Future<void> showTtsDriveTransferScreen(
  BuildContext context,
  WidgetRef ref, {
  required String folderPath,
  required String? title,
}) {
  final l10n = AppLocalizations.of(context)!;
  final layout = resolveShellLayout(
    width: MediaQuery.sizeOf(context).width,
    breakpoint: ref.read(shellBreakpointProvider),
  );
  if (layout == ShellLayout.narrow) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title ?? l10n.ttsDrive_screenTitle)),
          body: SafeArea(
            child: TtsDriveTransferView(folderPath: folderPath, title: title),
          ),
        ),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: SizedBox(
        width: 680,
        height: 620,
        child: TtsDriveTransferView(
          folderPath: folderPath,
          title: title,
          showHeader: true,
        ),
      ),
    ),
  );
}

enum _ConfirmChoice { overwrite, skip }

/// The episodes of one novel, their state against Drive, and the operations
/// on them (spec tts-audio-drive-transfer).
class TtsDriveTransferView extends ConsumerStatefulWidget {
  const TtsDriveTransferView({
    super.key,
    required this.folderPath,
    required this.title,
    this.showHeader = false,
  });

  final String folderPath;
  final String? title;

  /// Draws the title and a close button, for the dialog form.
  final bool showHeader;

  @override
  ConsumerState<TtsDriveTransferView> createState() =>
      _TtsDriveTransferViewState();
}

class _TtsDriveTransferViewState extends ConsumerState<TtsDriveTransferView> {
  TtsDriveNovelTransfers? _transfers;
  Map<int, EpisodeTransferRow>? _rows;
  Object? _loadError;
  final _selected = <int>{};

  bool _running = false;

  /// Between a press and the transfer starting (the overwrite check and its
  /// dialog): a second press must not start a second batch alongside.
  bool _starting = false;
  TransferProgress? _progress;
  TransferCancelToken? _cancel;
  List<String> _messages = const [];
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loadError = null);
    try {
      final transfers =
          _transfers ??
          await ref.read(ttsDriveServiceFactoryProvider)(
            folderPath: widget.folderPath,
            title: widget.title,
          );
      final rows = await transfers.loadStatuses();
      if (!mounted) return;
      setState(() {
        _transfers = transfers;
        _rows = rows;
        _selected.removeWhere((e) => !rows.containsKey(e));
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _loadError = e);
    }
  }

  List<EpisodeTransferRow> get _sortedRows =>
      (_rows?.values.toList() ?? [])
        ..sort((a, b) => a.episode.compareTo(b.episode));

  List<int> _episodesWhere(bool Function(EpisodeTransferRow row) test) => [
    for (final row in _sortedRows)
      if (test(row)) row.episode,
  ];

  bool get _canOperate =>
      !_running &&
      !_starting &&
      _transfers != null &&
      ref.watch(ttsDriveAccessProvider) == TtsDriveAccess.signedIn;

  // --- operations -----------------------------------------------------------

  Future<void> _transfer(
    TransferDirection direction,
    List<int> episodes,
  ) async {
    if (_starting || _running) return;
    final transfers = _transfers!;
    setState(() => _starting = true);
    final List<int> targets;
    try {
      final chosen = await _confirmTargets(transfers, direction, episodes);
      if (chosen == null || chosen.isEmpty || !mounted) return;
      targets = chosen;
    } catch (e) {
      if (mounted) {
        setState(() {
          _messages = [_reason(AppLocalizations.of(context)!, e)];
          _messageIsError = true;
        });
      }
      return;
    } finally {
      if (mounted) setState(() => _starting = false);
    }

    final cancel = TransferCancelToken();
    setState(() {
      _running = true;
      _cancel = cancel;
      _progress = null;
      _messages = const [];
    });
    final outcome = await transfers.runBatch(
      direction,
      targets,
      cancel: cancel,
      onProgress: (progress) {
        if (mounted) setState(() => _progress = progress);
      },
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _cancel = null;
      _messages = _describe(outcome);
      _messageIsError = outcome.error != null;
      _selected.removeAll(outcome.done);
    });
    await _load();
  }

  /// [episodes] less those the reader chose to leave out after the overwrite
  /// check, or null when they called it off.
  Future<List<int>?> _confirmTargets(
    TtsDriveNovelTransfers transfers,
    TransferDirection direction,
    List<int> episodes,
  ) async {
    var targets = episodes;
    final confirmations = await transfers.confirmationsFor(direction, episodes);
    if (!mounted) return null;
    if (confirmations.isNotEmpty) {
      final choice = await showDialog<_ConfirmChoice>(
        context: context,
        builder: (_) => _OverwriteDialog(
          direction: direction,
          confirmations: confirmations,
          formatTime: _formatTime,
        ),
      );
      if (!mounted) return null;
      switch (choice) {
        case _ConfirmChoice.overwrite:
          break;
        case _ConfirmChoice.skip:
          final asked = {for (final c in confirmations) c.episode};
          targets = [
            for (final e in episodes)
              if (!asked.contains(e)) e,
          ];
        case null:
          return null;
      }
    }
    return targets;
  }

  Future<void> _deleteSelected(List<int> episodes) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.ttsDrive_deleteTitle),
        content: Text(l10n.ttsDrive_deleteEpisodesBody(episodes.length)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.ttsDrive_abort),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              l10n.ttsDrive_delete,
              style: TextStyle(
                color: Theme.of(dialogContext).colorScheme.error,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _running = true;
      _progress = null;
      _messages = const [];
    });
    try {
      await _transfers!.deleteFromDrive(episodes);
      if (!mounted) return;
      setState(() {
        _messages = [l10n.ttsDrive_resultDeleted];
        _messageIsError = false;
        _selected.removeAll(episodes);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages = [_reason(l10n, e)];
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _running = false);
    }
    await _load();
  }

  List<String> _describe(BatchOutcome outcome) {
    final l10n = AppLocalizations.of(context)!;
    final inUse = outcome.skipped.values
        .where((r) => r == TransferSkipReason.inUse)
        .length;
    final notAllowed = outcome.skipped.length - inUse;
    return [
      if (outcome.done.isNotEmpty)
        l10n.ttsDrive_resultDone(outcome.done.length),
      if (inUse > 0) l10n.ttsDrive_resultSkippedInUse(inUse),
      if (notAllowed > 0) l10n.ttsDrive_resultSkippedNotAllowed(notAllowed),
      if (outcome.cancelled) l10n.ttsDrive_resultCancelled,
      if (outcome.error case final error?)
        l10n.ttsDrive_resultFailed(
          outcome.failedEpisode ?? 0,
          _reason(l10n, error),
        ),
    ];
  }

  static String _reason(AppLocalizations l10n, Object error) => switch (error) {
    DriveVersionIncompleteException() => l10n.ttsDrive_errorIncomplete,
    SyncReauthRequired() || SyncNotSignedIn() => l10n.ttsDrive_errorReauth,
    SegmentAudioUnavailableException() => l10n.ttsDrive_errorAudio,
    _ => '$error',
  };

  String _formatTime(DateTime? at) {
    if (at == null) return '';
    final locale = Localizations.localeOf(context).toLanguageTag();
    return DateFormat.yMd(locale).add_Hm().format(at.toLocal());
  }

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final access = ref.watch(ttsDriveAccessProvider);
    final rows = _rows;
    final loadError = _loadError;

    final Widget body;
    if (loadError != null) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.ttsDrive_loadFailed(_reason(l10n, loadError))),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: Text(l10n.ttsDrive_retry)),
          ],
        ),
      );
    } else if (rows == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (rows.isEmpty) {
      body = Center(child: Text(l10n.ttsDrive_empty));
    } else {
      body = ListView(
        children: [for (final row in _sortedRows) _rowTile(l10n, theme, row)],
      );
    }

    // A transfer left running behind a closed screen would record Drive
    // hashes from its starting snapshot over audio regenerated meanwhile, so
    // the screen stays until it ends (cancel is the way out).
    return PopScope(
      canPop: !_running,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeader) _header(l10n, theme),
            if (access == TtsDriveAccess.needsReauth)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  l10n.ttsDrive_needsReauth,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            if (_messages.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final message in _messages)
                      Text(
                        message,
                        style: _messageIsError
                            ? TextStyle(color: theme.colorScheme.error)
                            : null,
                      ),
                  ],
                ),
              ),
            Expanded(child: body),
            const Divider(),
            if (_running) _progressPanel(l10n) else _actions(l10n),
          ],
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n, ThemeData theme) {
    final title = widget.title;
    return Row(
      children: [
        Expanded(
          child: Text(
            title == null
                ? l10n.ttsDrive_screenTitle
                : '${l10n.ttsDrive_screenTitle}: $title',
            style: theme.textTheme.titleMedium,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        IconButton(
          tooltip: l10n.ttsDrive_close,
          icon: const Icon(Icons.close),
          onPressed: _running ? null : () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  Widget _rowTile(
    AppLocalizations l10n,
    ThemeData theme,
    EpisodeTransferRow row,
  ) {
    final status = row.status;
    final selectable = status.canPush || status.canPull || row.remote != null;
    final remote = row.remote;
    final notes = <String>[
      if (remote != null)
        l10n.ttsDrive_writtenBy(
          remote.writtenBy,
          _formatTime(remote.writtenAt),
        ),
      if (row.missingVoices.isNotEmpty)
        l10n.ttsDrive_missingVoices(row.missingVoices.join(', ')),
      ..._blockNotes(l10n, status),
    ];
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Checkbox(
        key: ValueKey('tts-drive-check-${row.episode}'),
        value: _selected.contains(row.episode),
        onChanged: selectable && !_running
            ? (checked) => setState(() {
                if (checked ?? false) {
                  _selected.add(row.episode);
                } else {
                  _selected.remove(row.episode);
                }
              })
            : null,
      ),
      title: Text(l10n.ttsDrive_episode(row.episode)),
      subtitle: notes.isEmpty
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [for (final note in notes) Text(note)],
            ),
      trailing: Text(
        _stateLabel(l10n, status.state),
        style: theme.textTheme.labelLarge,
      ),
    );
  }

  static List<String> _blockNotes(
    AppLocalizations l10n,
    EpisodeTransferStatus status,
  ) {
    final blocks = {status.pushBlock, status.pullBlock};
    return [
      if (blocks.contains(PushBlock.inUse) || blocks.contains(PullBlock.inUse))
        l10n.ttsDrive_noteInUse,
      if (blocks.contains(PullBlock.noLocalText)) l10n.ttsDrive_noteNoLocalText,
      if (blocks.contains(PullBlock.textDiffers)) l10n.ttsDrive_noteTextDiffers,
      if (blocks.contains(PushBlock.staleAudio)) l10n.ttsDrive_noteStaleAudio,
      if (blocks.contains(PullBlock.newerFormat) ||
          blocks.contains(PushBlock.newerFormat))
        l10n.ttsDrive_noteNewerFormat,
    ];
  }

  static String _stateLabel(
    AppLocalizations l10n,
    EpisodeTransferState state,
  ) => switch (state) {
    EpisodeTransferState.same => l10n.ttsDrive_stateSame,
    EpisodeTransferState.localChanged => l10n.ttsDrive_stateLocalChanged,
    EpisodeTransferState.driveChanged => l10n.ttsDrive_stateDriveChanged,
    EpisodeTransferState.bothChanged => l10n.ttsDrive_stateBothChanged,
    EpisodeTransferState.textDiffers => l10n.ttsDrive_stateTextDiffers,
    EpisodeTransferState.localOnly => l10n.ttsDrive_stateLocalOnly,
    EpisodeTransferState.driveOnly => l10n.ttsDrive_stateDriveOnly,
  };

  Widget _actions(AppLocalizations l10n) {
    final enabled = _canOperate;
    VoidCallback? action(List<int> episodes, void Function(List<int>) run) =>
        enabled && episodes.isNotEmpty ? () => run(episodes) : null;
    bool chosen(EpisodeTransferRow row) => _selected.contains(row.episode);

    final pushAll = _episodesWhere((r) => r.status.isBulkPushTarget);
    final pullAll = _episodesWhere((r) => r.status.isBulkPullTarget);
    final pushChosen = _episodesWhere((r) => chosen(r) && r.status.canPush);
    final pullChosen = _episodesWhere((r) => chosen(r) && r.status.canPull);
    final deleteChosen = _episodesWhere((r) => chosen(r) && r.remote != null);

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilledButton(
          onPressed: action(
            pushAll,
            (e) => _transfer(TransferDirection.push, e),
          ),
          child: Text(l10n.ttsDrive_pushAll),
        ),
        FilledButton(
          onPressed: action(
            pullAll,
            (e) => _transfer(TransferDirection.pull, e),
          ),
          child: Text(l10n.ttsDrive_pullAll),
        ),
        OutlinedButton(
          onPressed: action(
            pushChosen,
            (e) => _transfer(TransferDirection.push, e),
          ),
          child: Text(l10n.ttsDrive_pushSelected),
        ),
        OutlinedButton(
          onPressed: action(
            pullChosen,
            (e) => _transfer(TransferDirection.pull, e),
          ),
          child: Text(l10n.ttsDrive_pullSelected),
        ),
        OutlinedButton(
          onPressed: action(deleteChosen, _deleteSelected),
          child: Text(l10n.ttsDrive_deleteSelected),
        ),
      ],
    );
  }

  Widget _progressPanel(AppLocalizations l10n) {
    final progress = _progress;
    final cancel = _cancel;
    final filesTotal = progress?.filesTotal ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (progress != null)
          Text(
            l10n.ttsDrive_progressEpisodes(
              progress.episodesDone,
              progress.episodeCount,
            ),
          ),
        if (filesTotal > 0)
          Text(l10n.ttsDrive_progressFiles(progress!.filesDone, filesTotal)),
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: filesTotal > 0 ? progress!.filesDone / filesTotal : null,
        ),
        if (cancel != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: cancel.isCancelled
                  ? null
                  : () => setState(cancel.cancel),
              child: Text(l10n.ttsDrive_cancel),
            ),
          ),
      ],
    );
  }
}

class _OverwriteDialog extends StatelessWidget {
  const _OverwriteDialog({
    required this.direction,
    required this.confirmations,
    required this.formatTime,
  });

  final TransferDirection direction;
  final List<TransferConfirmation> confirmations;
  final String Function(DateTime? at) formatTime;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final push = direction == TransferDirection.push;
    return AlertDialog(
      title: Text(
        push ? l10n.ttsDrive_confirmPushTitle : l10n.ttsDrive_confirmPullTitle,
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              push
                  ? l10n.ttsDrive_confirmPushBody
                  : l10n.ttsDrive_confirmPullBody,
            ),
            const SizedBox(height: 8),
            for (final c in confirmations)
              Text(
                l10n.ttsDrive_confirmEntry(
                  c.episode,
                  c.writtenBy ?? '',
                  formatTime(c.writtenAt),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.ttsDrive_abort),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_ConfirmChoice.skip),
          child: Text(l10n.ttsDrive_confirmSkip(confirmations.length)),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_ConfirmChoice.overwrite),
          child: Text(l10n.ttsDrive_confirmOverwrite),
        ),
      ],
    );
  }
}
