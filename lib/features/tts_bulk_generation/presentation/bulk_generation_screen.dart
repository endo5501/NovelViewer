import 'dart:async';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:path/path.dart' as p;

import '../../../shared/layout/shell_layout.dart';
import '../../../shared/providers/layout_providers.dart';
import '../data/bulk_generator.dart';
import '../data/tts_multi_episode_runner.dart';
import '../domain/bulk_episode.dart';
import '../providers/bulk_generation_providers.dart';

/// Opens one novel's bulk generation screen: a dialog on a wide display, a
/// full-screen page on a narrow one (an iPhone).
Future<void> showBulkGenerationScreen(
  BuildContext context,
  WidgetRef ref, {
  required String folderPath,
  required String title,
}) {
  final layout = resolveShellLayout(
    width: MediaQuery.sizeOf(context).width,
    breakpoint: ref.read(shellBreakpointProvider),
  );
  if (layout == ShellLayout.narrow) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(title)),
          body: SafeArea(
            child: BulkGenerationView(folderPath: folderPath, title: title),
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
        child: BulkGenerationView(
          folderPath: folderPath,
          title: title,
          showHeader: true,
        ),
      ),
    ),
  );
}

/// The episodes of one novel, their choice, and the run over them (spec
/// tts-multi-episode-generation).
class BulkGenerationView extends ConsumerStatefulWidget {
  const BulkGenerationView({
    super.key,
    required this.folderPath,
    required this.title,
    this.showHeader = false,
  });

  final String folderPath;
  final String title;

  /// Draws the title and a close button, for the dialog form.
  final bool showHeader;

  @override
  ConsumerState<BulkGenerationView> createState() => _BulkGenerationViewState();
}

class _BulkGenerationViewState extends ConsumerState<BulkGenerationView>
    with WidgetsBindingObserver {
  late final BulkGenerator _generator = ref.read(bulkGeneratorFactoryProvider)(
    folderPath: widget.folderPath,
  );
  final _count = TextEditingController(text: '10');

  List<BulkEpisode>? _episodes;
  Object? _loadError;

  /// Tells the latest load from one that a later load has overtaken.
  int _loads = 0;
  final _selected = <String>{};

  /// The run going on, which completes once the engine is released.
  Future<void>? _run;
  bool _cancelling = false;
  BulkProgress? _progress;
  List<({String text, bool isError})> _messages = const [];

  /// While a dialog of this screen is up, so that a second one is not opened.
  bool _asking = false;

  /// From the reader agreeing to leave until the run has ended.
  bool _closing = false;

  bool get _running => _run != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // The screen does not close during a run, but its tree may be torn down.
    if (_running) _generator.cancel();
    _count.dispose();
    super.dispose();
  }

  /// Ends the synthesis before the process exits: the GPU engine's static
  /// destructors must not race with a synthesis (as in `TtsControlsBar`).
  @override
  Future<AppExitResponse> didRequestAppExit() async {
    _generator.cancel();
    await _run;
    return AppExitResponse.exit;
  }

  Future<void> _load() async {
    final load = ++_loads;
    try {
      final episodes = await _generator.loadEpisodes();
      if (!mounted || load != _loads) return;
      setState(() {
        _loadError = null;
        _episodes = episodes;
        final selectable = {
          for (final e in episodes)
            if (e.selectable) e.fileName,
        };
        _selected.retainAll(selectable);
      });
    } catch (e) {
      if (!mounted || load != _loads) return;
      setState(() => _loadError = e);
    }
  }

  /// Reads one episode again. The others are as they were, and reading them
  /// all after each would add up over a long novel.
  Future<void> _refresh(String fileName) async {
    final load = _loads;
    try {
      final episode = await _generator.loadEpisode(fileName);
      if (episode == null || !mounted || load != _loads) return;
      setState(() {
        _episodes = [
          for (final e in _episodes!) e.fileName == fileName ? episode : e,
        ];
      });
    } catch (_) {
      // Only the display: the list is read again when the run ends.
    }
  }

  // --- selection ------------------------------------------------------------

  int get _countValue => int.tryParse(_count.text) ?? 0;

  Future<void> _selectFromCurrent() async {
    String? current;
    try {
      current = await _generator.currentEpisode();
    } catch (_) {
      // Without it the selection starts at the first episode.
    }
    if (!mounted || _running) return;
    _select(
      selectFromCurrent(_episodes!, current: current, count: _countValue),
    );
  }

  void _select(Set<String> fileNames) => setState(() {
    _selected
      ..clear()
      ..addAll(fileNames);
  });

  // --- running --------------------------------------------------------------

  Future<void> _start() async {
    if (_running || _asking) return;
    final l10n = AppLocalizations.of(context)!;
    final block = _generator.startBlock;
    if (block != null) {
      setState(
        () => _messages = [
          (
            text: switch (block) {
              BulkStartBlock.speaking => l10n.ttsBulk_blockSpeaking,
              BulkStartBlock.modelNotReady => l10n.tts_modelNeedsRedownload,
            },
            isError: true,
          ),
        ],
      );
      return;
    }

    final chosen = [
      for (final e in _episodes!)
        if (_selected.contains(e.fileName)) e,
    ];
    final revised = [
      for (final e in chosen)
        if (e.state == BulkEpisodeState.textDiffers) e,
    ];
    if (revised.isNotEmpty) {
      final agreed = await _ask(
        title: l10n.ttsBulk_rebuildTitle,
        body: [
          l10n.ttsBulk_rebuildBody,
          '',
          for (final e in revised) _nameOf(e.fileName),
        ].join('\n'),
        yes: l10n.ttsBulk_rebuildConfirm,
        no: l10n.ttsBulk_abort,
      );
      if (!agreed || !mounted) return;
    }

    final run = _runOver([
      for (final e in chosen)
        BulkTarget(
          fileName: e.fileName,
          path: e.path,
          rebuild: e.state == BulkEpisodeState.textDiffers,
        ),
    ]);
    setState(() {
      _run = run;
      _cancelling = false;
      _progress = null;
      _messages = const [];
    });
  }

  Future<void> _runOver(List<BulkTarget> targets) async {
    List<({String text, bool isError})> messages;
    try {
      final outcome = await _generator.run(
        targets,
        onProgress: (progress) {
          if (mounted) setState(() => _progress = progress);
        },
        onEpisodeDone: _refresh,
      );
      if (!mounted) return;
      messages = _describe(outcome);
    } catch (e) {
      messages = [(text: '$e', isError: true)];
    }
    if (!mounted) return;
    setState(() {
      _run = null;
      _progress = null;
      _messages = messages;
    });
    await _load();
  }

  void _cancel() {
    setState(() => _cancelling = true);
    _generator.cancel();
  }

  /// Leaves the screen, after asking whether to end the run that is going on.
  Future<void> _close() async {
    if (_asking || _closing) return;
    if (_running) {
      final l10n = AppLocalizations.of(context)!;
      final agreed = await _ask(
        title: l10n.ttsBulk_closeTitle,
        body: l10n.ttsBulk_closeBody,
        yes: l10n.ttsBulk_closeConfirm,
        no: l10n.ttsBulk_keepGoing,
      );
      if (!agreed || !mounted) return;
      _closing = true;
      if (_run case final run?) {
        _cancel();
        await run;
      }
      if (!mounted) return;
    }
    // The reader may have left by themselves once the run had ended.
    if (ModalRoute.of(context)?.isCurrent ?? false) {
      Navigator.of(context).pop();
    }
  }

  Future<bool> _ask({
    required String title,
    required String body,
    required String yes,
    required String no,
  }) async {
    _asking = true;
    try {
      final answer = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(title),
          content: SingleChildScrollView(child: Text(body)),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(no),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(yes),
            ),
          ],
        ),
      );
      return answer ?? false;
    } finally {
      _asking = false;
    }
  }

  List<({String text, bool isError})> _describe(BulkOutcome outcome) {
    final l10n = AppLocalizations.of(context)!;
    String entry(BulkFailure failure) => l10n.ttsBulk_failureEntry(
      _nameOf(failure.fileName),
      failure.kind == BulkFailureKind.textChanged
          ? l10n.ttsBulk_reasonTextChanged
          : failure.reason ?? l10n.ttsBulk_reasonUnknown,
    );
    return [
      if (outcome.completed.isNotEmpty)
        (
          text: l10n.ttsBulk_resultDone(outcome.completed.length),
          isError: false,
        ),
      if (outcome.cancelled)
        (text: l10n.ttsBulk_resultCancelled, isError: false),
      if (outcome.stoppedBy case final failure?) ...[
        (text: l10n.ttsBulk_resultStopped, isError: true),
        (text: entry(failure), isError: true),
      ],
      if (outcome.failures.isNotEmpty) ...[
        (
          text: l10n.ttsBulk_resultFailures(outcome.failures.length),
          isError: true,
        ),
        for (final failure in outcome.failures)
          (text: entry(failure), isError: true),
      ],
    ];
  }

  static String _nameOf(String fileName) =>
      p.basenameWithoutExtension(fileName);

  // --- build ----------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final episodes = _episodes;
    final loadError = _loadError;

    final Widget body;
    if (loadError != null) {
      body = Center(child: Text(l10n.ttsBulk_loadFailed('$loadError')));
    } else if (episodes == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (episodes.isEmpty) {
      body = Center(child: Text(l10n.ttsBulk_empty));
    } else {
      body = ListView.builder(
        itemCount: episodes.length,
        itemBuilder: (_, index) => _episodeTile(l10n, theme, episodes[index]),
      );
    }

    return PopScope(
      canPop: !_running,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.showHeader) _header(l10n, theme),
            if (_messages.isNotEmpty) _messagePanel(theme),
            Expanded(child: body),
            const Divider(),
            if (_running)
              _progressPanel(l10n)
            else if (episodes != null && episodes.isNotEmpty)
              _actions(l10n),
          ],
        ),
      ),
    );
  }

  Widget _header(AppLocalizations l10n, ThemeData theme) => Row(
    children: [
      Expanded(
        child: Text(
          '${l10n.ttsBulk_menuItem}: ${widget.title}',
          style: theme.textTheme.titleMedium,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      IconButton(
        tooltip: l10n.ttsBulk_close,
        icon: const Icon(Icons.close),
        onPressed: _close,
      ),
    ],
  );

  /// Scrolls within a bound: every episode may have failed.
  Widget _messagePanel(ThemeData theme) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxHeight: 160),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final message in _messages)
              Text(
                message.text,
                style: message.isError
                    ? TextStyle(color: theme.colorScheme.error)
                    : null,
              ),
          ],
        ),
      ),
    ),
  );

  Widget _episodeTile(
    AppLocalizations l10n,
    ThemeData theme,
    BulkEpisode episode,
  ) => ListTile(
    dense: true,
    contentPadding: EdgeInsets.zero,
    leading: Checkbox(
      key: ValueKey('tts-bulk-check-${episode.fileName}'),
      value: _selected.contains(episode.fileName),
      onChanged: episode.selectable && !_running
          ? (checked) => setState(() {
              if (checked ?? false) {
                _selected.add(episode.fileName);
              } else {
                _selected.remove(episode.fileName);
              }
            })
          : null,
    ),
    title: Text(_nameOf(episode.fileName)),
    trailing: Text(switch (episode.state) {
      BulkEpisodeState.none => l10n.ttsBulk_stateNone,
      BulkEpisodeState.partial => l10n.ttsBulk_statePartial(
        episode.satisfied,
        episode.total,
      ),
      BulkEpisodeState.completed => l10n.ttsBulk_stateCompleted,
      BulkEpisodeState.textDiffers => l10n.ttsBulk_stateTextDiffers,
    }, style: theme.textTheme.labelLarge),
  );

  Widget _actions(AppLocalizations l10n) => Wrap(
    spacing: 8,
    runSpacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      SizedBox(
        width: 72,
        child: TextField(
          controller: _count,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: InputDecoration(
            labelText: l10n.ttsBulk_countLabel,
            isDense: true,
          ),
          onChanged: (_) => setState(() {}),
        ),
      ),
      OutlinedButton(
        onPressed: _countValue > 0 ? _selectFromCurrent : null,
        child: Text(l10n.ttsBulk_selectFromCurrent),
      ),
      OutlinedButton(
        onPressed: () => _select(selectAllPending(_episodes!)),
        child: Text(l10n.ttsBulk_selectAllPending),
      ),
      TextButton(
        onPressed: _selected.isEmpty ? null : () => _select(const {}),
        child: Text(l10n.ttsBulk_clearSelection),
      ),
      FilledButton(
        onPressed: _selected.isEmpty ? null : _start,
        child: Text(l10n.ttsBulk_start(_selected.length)),
      ),
    ],
  );

  Widget _progressPanel(AppLocalizations l10n) {
    final progress = _progress;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (progress != null) ...[
          Text(
            l10n.ttsBulk_progressEpisode(
              progress.episode,
              progress.episodeCount,
              _nameOf(progress.fileName),
            ),
          ),
          Text(
            progress.loadingModel
                ? l10n.ttsBulk_loadingModel
                : l10n.ttsBulk_progressSentence(
                    progress.sentence,
                    progress.sentenceCount,
                  ),
          ),
        ],
        const SizedBox(height: 8),
        LinearProgressIndicator(
          value: progress == null || progress.loadingModel
              ? null
              : (progress.sentence - 1) / progress.sentenceCount,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: OutlinedButton(
            onPressed: _cancelling ? null : _cancel,
            child: Text(
              _cancelling ? l10n.ttsBulk_cancelling : l10n.ttsBulk_cancel,
            ),
          ),
        ),
      ],
    );
  }
}
