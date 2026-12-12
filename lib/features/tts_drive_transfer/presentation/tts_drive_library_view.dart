import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

import '../../../shared/layout/shell_layout.dart';
import '../../../shared/providers/layout_providers.dart';
import '../../novel_metadata_db/providers/novel_metadata_providers.dart';
import '../../progress_sync/data/oauth/progress_sync_auth.dart';
import '../data/tts_drive_library.dart';
import '../providers/tts_drive_transfer_providers.dart';
import 'tts_drive_transfer_screen.dart';

/// A size on Drive as the overview shows it: KB below a megabyte, MB above.
String formatDriveBytes(int bytes) {
  const kb = 1024;
  const mb = 1024 * kb;
  const gb = 1024 * mb;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(2)} GB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / kb).ceil()} KB';
}

/// Opens the overview of TTS audio on Drive: a dialog on a wide display, a
/// full-screen page on a narrow one.
Future<void> showTtsDriveLibrary(BuildContext context, WidgetRef ref) {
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
          appBar: AppBar(title: Text(l10n.ttsDrive_libraryTitle)),
          body: const SafeArea(child: TtsDriveLibraryView()),
        ),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.ttsDrive_libraryTitle),
      content: const SizedBox(
        width: 520,
        height: 480,
        child: TtsDriveLibraryView(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(l10n.ttsDrive_close),
        ),
      ],
    ),
  );
}

/// Every novel with TTS audio on Drive, including novels no longer on this
/// device, with the room each takes (spec "同期セクションの「音声の管理」").
class TtsDriveLibraryView extends ConsumerStatefulWidget {
  const TtsDriveLibraryView({super.key});

  @override
  ConsumerState<TtsDriveLibraryView> createState() =>
      _TtsDriveLibraryViewState();
}

class _TtsDriveLibraryViewState extends ConsumerState<TtsDriveLibraryView> {
  TtsDriveOverview? _overview;
  Object? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final overview = await ref.read(ttsDriveLibraryProvider).overview();
      if (mounted) setState(() => _overview = overview);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _open(String novelId, String title) async {
    final folder = await ref.read(ttsDriveNovelFolderProvider)(novelId);
    if (folder == null || !mounted) return;
    await showTtsDriveTransferScreen(
      context,
      ref,
      folderPath: folder,
      title: title,
    );
    if (mounted) await _load();
  }

  Future<void> _delete(String novelId, String title) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.ttsDrive_deleteTitle),
        content: Text(l10n.ttsDrive_deleteNovelBody(title)),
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
    setState(() => _busy = true);
    try {
      await ref.read(ttsDriveLibraryProvider).deleteNovel(novelId);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _error == null) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final access = ref.watch(ttsDriveAccessProvider);
    final localTitles = {
      for (final novel in ref.watch(allNovelsProvider).value ?? const [])
        novel.folderName: novel.title,
    };
    final overview = _overview;
    final error = _error;

    final Widget body;
    if (error != null) {
      final reason = error is SyncReauthRequired || error is SyncNotSignedIn
          ? l10n.ttsDrive_errorReauth
          : '$error';
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(l10n.ttsDrive_loadFailed(reason)),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _load, child: Text(l10n.ttsDrive_retry)),
          ],
        ),
      );
    } else if (overview == null) {
      body = const Center(child: CircularProgressIndicator());
    } else if (overview.novels.isEmpty) {
      body = Center(child: Text(l10n.ttsDrive_libraryEmpty));
    } else {
      body = ListView(
        children: [
          for (final novel in overview.novels)
            _novelTile(l10n, novel, localTitles[novel.novelId]),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (access == TtsDriveAccess.needsReauth)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              l10n.ttsDrive_needsReauth,
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        if (overview != null && overview.novels.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              l10n.ttsDrive_libraryTotal(formatDriveBytes(overview.totalBytes)),
              style: theme.textTheme.titleSmall,
            ),
          ),
        if (_busy) const LinearProgressIndicator(),
        Expanded(child: body),
      ],
    );
  }

  Widget _novelTile(
    AppLocalizations l10n,
    TtsDriveNovelSummary novel,
    String? localTitle,
  ) {
    final title = localTitle ?? novel.title ?? novel.novelId;
    final here = localTitle != null;
    final enabled = !_busy;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.ttsDrive_libraryNovel(
              novel.episodeCount,
              formatDriveBytes(novel.totalBytes),
            ),
          ),
          if (!here) Text(l10n.ttsDrive_libraryNotHere),
        ],
      ),
      trailing: Wrap(
        spacing: 4,
        children: [
          if (here)
            TextButton(
              onPressed: enabled ? () => _open(novel.novelId, title) : null,
              child: Text(l10n.ttsDrive_libraryOpen),
            ),
          IconButton(
            key: ValueKey('tts-drive-delete-${novel.novelId}'),
            tooltip: l10n.ttsDrive_libraryDelete,
            icon: const Icon(Icons.delete_outline),
            onPressed: enabled ? () => _delete(novel.novelId, title) : null,
          ),
        ],
      ),
    );
  }
}
