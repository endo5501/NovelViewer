import 'dart:async';
import 'dart:io' show Directory, FileSystemException;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/shared/gestures/pointer_kinds.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/file_browser/data/file_system_service.dart';
import 'package:novel_viewer/features/file_browser/domain/download_source.dart';
import 'package:novel_viewer/features/file_browser/domain/novel_folder_classifier.dart';
import 'package:novel_viewer/features/file_browser/domain/move_destination.dart';
import 'package:novel_viewer/features/file_browser/domain/reading_progress_badge.dart';
import 'package:novel_viewer/features/novel_update_check/presentation/update_check_progress_dialog.dart';
import 'package:novel_viewer/features/file_browser/domain/move_follow.dart';
import 'package:novel_viewer/features/file_browser/presentation/move_destination_dialog.dart';
import 'package:novel_viewer/features/file_browser/providers/file_browser_providers.dart';
import 'package:novel_viewer/features/novel_delete/providers/novel_delete_providers.dart';
import 'package:novel_viewer/features/llm_summary/providers/llm_summary_providers.dart';
import 'package:novel_viewer/features/novel_reference/presentation/reference_sources_dialog.dart';
import 'package:novel_viewer/features/novel_reference/providers/novel_reference_providers.dart';
import 'package:novel_viewer/features/novel_metadata_db/providers/novel_metadata_providers.dart';
import 'package:novel_viewer/shared/utils/novel_id_resolver.dart';
import 'package:novel_viewer/features/novel_refresh/domain/refresh_target.dart';
import 'package:novel_viewer/features/reading_context/providers/reading_context_providers.dart';
import 'package:novel_viewer/features/novel_refresh/presentation/refresh_progress_dialog.dart';
import 'package:novel_viewer/features/text_download/presentation/download_dialog.dart';
import 'package:novel_viewer/features/file_browser/presentation/rename_title_dialog.dart';
import 'package:novel_viewer/features/file_browser/presentation/new_folder_dialog.dart';
import 'package:novel_viewer/features/tts/domain/tts_episode_status.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_session.dart';
import 'package:novel_viewer/features/tts_bulk_generation/presentation/bulk_generation_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/presentation/tts_drive_transfer_screen.dart';
import 'package:novel_viewer/features/tts_drive_transfer/providers/tts_drive_transfer_providers.dart';
import 'package:novel_viewer/shared/database/folder_db_handles.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';

final _log = Logger('file_browser');

/// Returns the parent directory of [currentDir], or null if navigation up is
/// not allowed.
///
/// When [libraryPath] is provided, navigation is confined to the library: the
/// function returns null when [currentDir] is at (or outside) the library
/// root, so the file browser never escapes the NovelViewer folder. Without
/// [libraryPath] it falls back to the filesystem root as the boundary.
String? getParentDirectory(String currentDir, {String? libraryPath}) {
  if (libraryPath != null) {
    if (p.equals(currentDir, libraryPath)) return null;
    if (!p.isWithin(libraryPath, currentDir)) return null;
  }
  final parent = p.dirname(currentDir);
  if (parent == currentDir) return null;
  return parent;
}

class FileBrowserPanel extends ConsumerStatefulWidget {
  const FileBrowserPanel({super.key});

  @override
  ConsumerState<FileBrowserPanel> createState() => _FileBrowserPanelState();
}

/// Fixed row height used both for `ListView.itemExtent` and for the index-
/// based scroll offset estimate. ListView's lazy materialisation means an
/// off-screen tile has no `BuildContext`, so we cannot rely on
/// `Scrollable.ensureVisible` against a per-tile GlobalKey for items that
/// have never been painted. A fixed itemExtent lets us compute the target
/// scroll offset directly from the item index.
///
/// Raised from the single-line 56.0 so a registered novel folder tile can show
/// a second line (the reading-progress bar) under its title without clipping.
/// File tiles share this extent and simply gain a little vertical breathing
/// room.
const double _kFileTileExtent = 64.0;

class _FileBrowserPanelState extends ConsumerState<FileBrowserPanel> {
  /// The file list's scroll controller, created by [_controllerForViewport] on
  /// the first build that has both a listing and a measured viewport.
  ///
  /// Deferring its creation is what lets the list open already sitting on the
  /// selected file. A closed [Drawer] unmounts its child, so in the narrow
  /// layout the whole panel is rebuilt from scratch every time the reader
  /// opens the file browser, and crossing the shell's layout breakpoint
  /// (rotating a tablet, resizing a window) does the same. The selection is
  /// already in place on such a remount, so it never transitions and the
  /// listener in [initState] never fires — the list would open at the top.
  /// Handing the controller its starting offset before the list is first laid
  /// out covers every one of those paths, without the panel having to know
  /// which one it is in and without a frame at the top first.
  ///
  /// Existing for the rest of the mount is also what keeps the placement to a
  /// single occasion: opening another folder while the panel stays mounted
  /// must not chase a selection carried over from the folder before it.
  ScrollController? _scrollController;

  @override
  void initState() {
    super.initState();
    // Auto-scroll the selected file into view whenever the selection
    // transitions to a new file (programmatic selection or a tap). Skipping
    // when the path is unchanged guards against unrelated rebuilds and
    // re-selection no-ops.
    ref.listenManual<FileEntry?>(selectedFileProvider, (prev, next) {
      if (next == null) return;
      if (prev?.path == next.path) return;
      _scheduleScrollTo(next);
    });
  }

  @override
  void dispose() {
    _scrollController?.dispose();
    super.dispose();
  }

  /// The position of [file] in the flat item list, or null when the current
  /// listing does not contain it.
  ///
  /// Files render after subdirectories, so the folder count is the offset
  /// between a file's index and its row.
  int? _flatIndexOf(DirectoryContents contents, FileEntry file) {
    final fileIndex = contents.files.indexWhere((f) => f.path == file.path);
    if (fileIndex < 0) return null;
    return contents.subdirectories.length + fileIndex;
  }

  /// The scroll offset that puts row [flatIndex] in the middle of a viewport
  /// [viewportHeight] tall, kept within [maxScrollExtent].
  ///
  /// Rows either side of the target stay visible, which is what makes the
  /// neighbouring episodes reachable from where the list lands.
  double _centeredOffset({
    required int flatIndex,
    required double viewportHeight,
    required double maxScrollExtent,
  }) {
    final centered =
        flatIndex * _kFileTileExtent - (viewportHeight - _kFileTileExtent) / 2;
    return centered.clamp(0.0, maxScrollExtent);
  }

  /// The controller for a list of [itemCount] rows in a viewport
  /// [viewportHeight] tall, created on first use and kept for the rest of the
  /// mount.
  ///
  /// The first call is the one that places the list: it starts the controller
  /// on the selected file rather than at the top. A fixed [_kFileTileExtent]
  /// makes both the target offset and the maximum scroll extent computable
  /// from the row count alone, so the offset is known before the list has ever
  /// been laid out and no frame is composited at the top on the way there.
  ScrollController _controllerForViewport({
    required double viewportHeight,
    required int itemCount,
    required DirectoryContents contents,
    required FileEntry? selectedFile,
  }) {
    final existing = _scrollController;
    if (existing != null) return existing;

    var initialOffset = 0.0;
    if (selectedFile != null) {
      final flatIndex = _flatIndexOf(contents, selectedFile);
      if (flatIndex != null) {
        initialOffset = _centeredOffset(
          flatIndex: flatIndex,
          viewportHeight: viewportHeight,
          maxScrollExtent: math.max(
            0.0,
            itemCount * _kFileTileExtent - viewportHeight,
          ),
        );
      }
    }
    return _scrollController = ScrollController(
      initialScrollOffset: initialOffset,
    );
  }

  /// Animates [file] to the middle of the viewport after the current frame.
  void _scheduleScrollTo(FileEntry file) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final controller = _scrollController;
      if (!mounted || controller == null || !controller.hasClients) return;
      final contents = ref.read(directoryContentsProvider).value;
      if (contents == null) return;
      final flatIndex = _flatIndexOf(contents, file);
      if (flatIndex == null) return;
      controller.animateTo(
        _centeredOffset(
          flatIndex: flatIndex,
          viewportHeight: controller.position.viewportDimension,
          maxScrollExtent: controller.position.maxScrollExtent,
        ),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final currentDir = ref.watch(currentDirectoryProvider);

    return Column(
      children: [
        _buildToolbar(context, currentDir),
        const Divider(height: 1),
        Expanded(
          child: currentDir == null
              ? Center(
                  child: Text(
                    AppLocalizations.of(
                      context,
                    )!.fileBrowser_selectFolderPrompt,
                  ),
                )
              : _buildFileList(context),
        ),
      ],
    );
  }

  /// Where [currentDir] stands relative to the registered novels.
  ///
  /// `known` is false while that cannot be told: the novel list still loading
  /// leaves the registered-name set empty, and an empty set makes every folder
  /// look unregistered. `novel` is the nearest registered novel folder at or
  /// above [currentDir], or null when there is none.
  ({bool known, DirectoryEntry? novel}) _novelAt(String currentDir) {
    final libraryPath = ref.watch(libraryPathProvider);
    final novels = ref.watch(allNovelsProvider).value;
    if (libraryPath == null || novels == null) {
      return (known: false, novel: null);
    }
    final titles = {for (final novel in novels) novel.folderName: novel.title};
    final path = resolveNovelFolderPath(
      libraryPath,
      currentDir,
      titles.keys.toSet(),
    );
    if (path == null) return (known: true, novel: null);
    final name = p.basename(path);
    return (
      known: true,
      novel: DirectoryEntry(name: name, path: path, displayName: titles[name]),
    );
  }

  Widget _buildToolbar(BuildContext context, String? currentDir) {
    var hasParent = false;
    var canCreateFolder = false;
    DirectoryEntry? novel;
    if (currentDir != null) {
      final libraryPath = ref.watch(libraryPathProvider);
      hasParent =
          getParentDirectory(currentDir, libraryPath: libraryPath) != null;
      final location = _novelAt(currentDir);
      novel = location.novel;
      // Only where we positively know it is neither a novel folder nor inside
      // one. Everything else that puts content into the library — the move
      // destination dialog, the download destination list — already refuses
      // the inside of a novel folder, and nothing in the application can move
      // an episode into a subfolder afterwards, so a folder created there
      // could only ever sit empty.
      canCreateFolder = location.known && novel == null;
    }
    return Padding(
      padding: const EdgeInsets.all(8.0),
      // Wrap rather than Row: in a column narrower than every button needs,
      // the last ones move to a second line instead of overflowing.
      child: Wrap(
        children: [
          if (currentDir != null)
            IconButton(
              icon: const Icon(Icons.arrow_upward),
              onPressed: hasParent ? () => _navigateToParent(currentDir) : null,
              tooltip: AppLocalizations.of(
                context,
              )!.fileBrowser_goToParentFolder,
            ),
          if (currentDir != null)
            IconButton(
              key: const Key('file_browser_new_folder_button'),
              icon: const Icon(Icons.create_new_folder),
              onPressed: canCreateFolder
                  ? () => _showNewFolderDialog(context, currentDir)
                  : null,
              tooltip: AppLocalizations.of(
                context,
              )!.fileBrowser_newFolderTooltip,
            ),
          // The drawer covers the app bar, so while the reader is here its
          // download button is out of reach — and it would mean a refresh
          // anyway if they had a novel open. Fetching something new belongs
          // with the library, which is what they are looking at.
          IconButton(
            key: const Key('file_browser_download_button'),
            icon: const Icon(Icons.download),
            onPressed: () => showDownloadDialog(context, ref),
            tooltip: AppLocalizations.of(context)!.fileBrowser_downloadTooltip,
          ),
          // Library-wide, whatever folder is open: it asks each site for its
          // episode total only, and marks novels that grew on their badges.
          IconButton(
            key: const Key('file_browser_update_check_button'),
            icon: const Icon(Icons.update),
            onPressed: () => startNovelUpdateCheck(context, ref),
            tooltip: AppLocalizations.of(context)!.updateCheck_title,
          ),
          // The folder tile's own menu, for the novel already open here:
          // reaching the tile means going up a level, which closes the open
          // episode. The Builder gives the menu the button's position.
          if (currentDir != null)
            Builder(
              builder: (buttonContext) => IconButton(
                key: const Key('file_browser_novel_menu_button'),
                icon: const Icon(Icons.more_horiz),
                onPressed: novel == null
                    ? null
                    : () => _showNovelMenuBelow(buttonContext, novel!),
                tooltip: AppLocalizations.of(
                  context,
                )!.fileBrowser_novelMenuTooltip,
              ),
            ),
        ],
      ),
    );
  }

  void _showNovelMenuBelow(BuildContext buttonContext, DirectoryEntry novel) {
    final button = buttonContext.findRenderObject()! as RenderBox;
    _showContextMenu(
      // The panel's context, not the button's: the chosen operation outlives
      // the menu and must not depend on the toolbar keeping this button.
      context,
      button.localToGlobal(button.size.bottomLeft(Offset.zero)),
      novel,
      true,
    );
  }

  void _showNewFolderDialog(BuildContext context, String currentDir) {
    final l10n = AppLocalizations.of(context)!;
    showDialog<String>(
      context: context,
      builder: (_) => NewFolderDialog(title: l10n.fileBrowser_newFolderTitle),
    ).then((name) async {
      if (name == null || name.isEmpty) return;
      try {
        await ref
            .read(fileSystemServiceProvider)
            .createDirectory(currentDir, name);
        if (!context.mounted) return;
        invalidateEpisodeListings(ref.invalidate);
      } on DirectoryOpException catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_directoryOpMessage(l10n, e))));
      }
    });
  }

  /// Maps a [DirectoryOpException] to a localized, user-facing message.
  String _directoryOpMessage(AppLocalizations l10n, DirectoryOpException e) {
    return switch (e.error) {
      DirectoryOpError.invalidName => l10n.fileBrowser_errorInvalidName,
      DirectoryOpError.nameCollision => l10n.fileBrowser_errorNameCollision,
      DirectoryOpError.notEmpty => l10n.fileBrowser_errorFolderNotEmpty,
      DirectoryOpError.intoSelfOrDescendant =>
        l10n.fileBrowser_errorMoveIntoSelf,
      DirectoryOpError.sourceNotFound => l10n.common_unknownError,
      DirectoryOpError.ioFailure => l10n.common_unknownError,
    };
  }

  Widget _buildFileList(BuildContext context) {
    final contentsAsync = ref.watch(directoryContentsProvider);
    final selectedFile = ref.watch(selectedFileProvider);
    final colorScheme = Theme.of(context).colorScheme;

    return contentsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          AppLocalizations.of(context)!.common_errorPrefix(error.toString()),
        ),
      ),
      data: (contents) {
        if (contents.isEmpty) {
          return Center(
            child: Text(AppLocalizations.of(context)!.fileBrowser_noFilesFound),
          );
        }

        // The set of registered novel folder names lets us classify each
        // subdirectory as a novel folder vs an organizational folder at any
        // depth (see [isNovelFolder]).
        final novels = ref.watch(allNovelsProvider).value ?? const [];
        final novelFolderNames = <String>{for (final n in novels) n.folderName};
        final badges =
            ref.watch(readingProgressBadgesProvider).value ?? const {};
        final items = [
          ...contents.subdirectories.map((dir) {
            final isNovel = isNovelFolder(dir.name, novelFolderNames);
            return _buildDirectoryTile(
              context,
              dir,
              isNovel,
              isNovel ? badges[dir.name] : null,
            );
          }),
          ...contents.files.map(
            (file) => _buildFileTile(
              context,
              file: file,
              contents: contents,
              isSelected: selectedFile?.path == file.path,
              colorScheme: colorScheme,
            ),
          ),
        ];

        // The viewport height decides where a centred row sits, so the
        // controller is created from inside a LayoutBuilder rather than in
        // initState. Only a build that reaches here creates it, which is what
        // leaves the placement to the first real listing: a panel mounted
        // while the directory is still loading returns the indicator above,
        // and an empty folder returns the message above.
        //
        // The controller is created even when nothing is selected, so that a
        // file tapped afterwards scrolls with the usual animation instead of
        // being overtaken by a placement meant for a remount.
        return LayoutBuilder(
          builder: (context, constraints) => ListView(
            controller: _controllerForViewport(
              viewportHeight: constraints.maxHeight,
              itemCount: items.length,
              contents: contents,
              selectedFile: selectedFile,
            ),
            itemExtent: _kFileTileExtent,
            children: items,
          ),
        );
      },
    );
  }

  Widget _buildFileTile(
    BuildContext context, {
    required FileEntry file,
    required DirectoryContents contents,
    required bool isSelected,
    required ColorScheme colorScheme,
  }) {
    final ttsStatus = contents.ttsStatuses[file.name];

    final tile = ListTile(
      leading: const Icon(Icons.description),
      title: Tooltip(
        message: file.name,
        child: Text(
          file.name,
          style: isSelected
              ? const TextStyle(fontWeight: FontWeight.w600)
              : null,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      trailing: switch (ttsStatus) {
        TtsEpisodeStatus.completed => const Icon(
          Icons.check_circle,
          color: Colors.green,
        ),
        TtsEpisodeStatus.partial || TtsEpisodeStatus.generating => const Icon(
          Icons.pie_chart,
          color: Colors.orange,
        ),
        null => null,
      },
      selected: isSelected,
      onTap: () {
        ref.read(selectedFileProvider.notifier).selectFile(file);
      },
    );

    if (!isSelected) return tile;

    // Wrap the ListTile in a transparent Material so the tile paints its
    // selection background and ink splashes on that Material rather than
    // through the outer DecoratedBox, which Flutter asserts against in
    // newer stable releases.
    return Container(
      key: const Key('selected_file_tile_decoration'),
      decoration: BoxDecoration(
        color: colorScheme.secondaryContainer,
        border: Border(left: BorderSide(color: colorScheme.primary, width: 4)),
      ),
      child: Material(type: MaterialType.transparency, child: tile),
    );
  }

  Widget _buildDirectoryTile(
    BuildContext context,
    DirectoryEntry dir,
    bool isNovel,
    ReadingProgressBadge? badge,
  ) {
    final tile = ListTile(
      leading: Icon(isNovel ? Icons.menu_book : Icons.folder),
      title: Tooltip(
        message: dir.displayName,
        // Hover only. Tooltip's default touch trigger is a long press, and it
        // registers its own recognizer deeper in the tree than the gesture
        // detector below, so it would win the arena and swallow the context
        // menu over the title — which is most of the tile. Hovering is handled
        // by a MouseRegion and does not go through triggerMode, so the desktop
        // behaviour is unchanged.
        triggerMode: TooltipTriggerMode.manual,
        child: Text(
          dir.displayName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      subtitle: badge == null ? null : _ReadingProgressBar(badge: badge),
      // Entering a folder still clears the selection, for now.
      //
      // Keeping the episode open while the browser moves elsewhere is the
      // point of the reading context, but it is not safe yet: TTS, bookmarks,
      // the dictionary and LLM analysis all still resolve "the current novel"
      // from this directory, and `setDirectory` releases the per-folder
      // database handles of the folder being left. With a selection left
      // behind, those would act on one novel's folder using another novel's
      // file. The clear is what makes that unreachable, so it stays until
      // those consumers move onto the reading context too.
      onTap: () {
        ref.read(currentDirectoryProvider.notifier).setDirectory(dir.path);
        ref.read(selectedFileProvider.notifier).clear();
      },
    );

    return GestureDetector(
      onSecondaryTapUp: (details) {
        _showContextMenu(context, details.globalPosition, dir, isNovel);
      },
      // The same menu, reached without a secondary mouse button. Restricted to
      // the pointers that need it: a mouse held down past the long-press
      // deadline would otherwise open the menu instead of entering the folder,
      // and it can already reach the menu with its secondary button.
      child: GestureDetector(
        supportedDevices: kNoSecondaryButtonPointerKinds,
        onLongPressStart: (details) {
          _showContextMenu(context, details.globalPosition, dir, isNovel);
        },
        child: tile,
      ),
    );
  }

  void _showContextMenu(
    BuildContext context,
    Offset position,
    DirectoryEntry dir,
    bool isNovel,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final source = isNovel ? _downloadSourceOf(dir.name) : null;
    final items = <PopupMenuEntry<String>>[
      if (isNovel)
        PopupMenuItem<String>(
          value: 'refresh',
          child: Text(l10n.fileBrowser_refreshMenuItem),
        ),
      if (source != null)
        PopupMenuItem<String>(
          value: 'openSource',
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.fileBrowser_openSourceMenuItem),
              Text(
                source.host,
                style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      if (isNovel)
        PopupMenuItem<String>(
          value: 'renameTitle',
          child: Text(l10n.fileBrowser_renameMenuItem),
        )
      else
        PopupMenuItem<String>(
          value: 'renameFolder',
          child: Text(l10n.fileBrowser_renameFolderMenuItem),
        ),
      if (isNovel && ref.read(llmSummarySupportedProvider))
        PopupMenuItem<String>(
          value: 'referenceSources',
          child: Text(l10n.fileBrowser_referenceSourcesMenuItem),
        ),
      if (isNovel && ref.read(ttsSupportedProvider))
        PopupMenuItem<String>(
          value: 'ttsBulk',
          child: Text(l10n.ttsBulk_menuItem),
        ),
      if (isNovel &&
          ref.read(ttsDriveAccessProvider).isShown &&
          ttsDriveCoversFolder(dir.name))
        PopupMenuItem<String>(
          value: 'ttsDrive',
          child: Text(l10n.ttsDrive_menuItem),
        ),
      PopupMenuItem<String>(
        value: 'move',
        child: Text(l10n.fileBrowser_moveMenuItem),
      ),
      PopupMenuItem<String>(
        value: isNovel ? 'delete' : 'deleteFolder',
        child: Text(
          l10n.fileBrowser_deleteMenuItem,
          style: const TextStyle(color: Colors.red),
        ),
      ),
    ];

    showMenu<String>(
      context: context,
      position: RelativeRect.fromLTRB(
        position.dx,
        position.dy,
        position.dx,
        position.dy,
      ),
      items: items,
    ).then((value) {
      if (!context.mounted) return;
      switch (value) {
        case 'refresh':
          _startRefresh(context, dir);
        case 'openSource':
          _openDownloadSource(context, source!);
        case 'renameTitle':
          _showRenameTitleDialog(context, dir);
        case 'renameFolder':
          _showRenameFolderDialog(context, dir);
        case 'referenceSources':
          showDialog<void>(
            context: context,
            builder: (_) => ReferenceSourcesDialog(
              folderName: dir.name,
              title: dir.displayName,
            ),
          );
        case 'ttsBulk':
          showBulkGenerationScreen(
            context,
            ref,
            folderPath: dir.path,
            title: dir.displayName,
          );
        case 'ttsDrive':
          showTtsDriveTransferScreen(
            context,
            ref,
            folderPath: dir.path,
            title: dir.displayName,
          );
        case 'move':
          _showMoveDialog(context, dir);
        case 'delete':
          _showDeleteConfirmation(context, dir);
        case 'deleteFolder':
          _showDeleteFolderConfirmation(context, dir);
      }
    });
  }

  /// The page the novel in [folderName] was downloaded from, if there is one
  /// to open.
  Uri? _downloadSourceOf(String folderName) {
    for (final novel in ref.read(allNovelsProvider).value ?? const []) {
      if (novel.folderName == folderName) return downloadSourceUri(novel);
    }
    return null;
  }

  Future<void> _openDownloadSource(BuildContext context, Uri source) async {
    // Taken before the wait: the panel can go away meanwhile (the drawer
    // closes), and a failure must still be shown.
    final navigator = Navigator.of(context, rootNavigator: true);
    final l10n = AppLocalizations.of(context)!;
    var opened = false;
    try {
      opened = await ref.read(openInBrowserProvider)(source);
      if (!opened) _log.warning('No browser opened the download source');
    } catch (e, stack) {
      _log.warning('Failed to open the download source', e, stack);
    }
    if (opened || !navigator.mounted) return;
    // Not a snack bar: the panel lives in a drawer, which would cover it.
    await showDialog<void>(
      context: navigator.context,
      builder: (dialogContext) => AlertDialog(
        content: Text(l10n.fileBrowser_openSourceFailed),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(l10n.common_closeButton),
          ),
        ],
      ),
    );
  }

  Future<void> _showMoveDialog(BuildContext context, DirectoryEntry dir) async {
    final libraryPath = ref.read(libraryPathProvider);
    if (libraryPath == null) return;

    final novels = ref.read(allNovelsProvider).value ?? const [];
    final novelFolderNames = <String>{for (final n in novels) n.folderName};
    final service = ref.read(fileSystemServiceProvider);

    final List<String> orgPaths;
    try {
      orgPaths = await service.listOrganizationalFolderTree(
        libraryPath,
        novelFolderNames,
      );
    } on FileSystemException {
      return;
    }
    if (!context.mounted) return;

    final destinations = buildMoveDestinations(
      libraryPath: libraryPath,
      organizationalFolderPaths: orgPaths,
      sourcePath: dir.path,
    );

    final destination = await showDialog<String>(
      context: context,
      builder: (_) => MoveDestinationDialog(destinations: destinations),
    );
    if (destination == null) return;
    if (!context.mounted) return;

    final l10n = AppLocalizations.of(context)!;
    await _outsideFolder(
      context,
      dir.path,
      // Keep the browser pointed at the moved content if it was open. The
      // open episode follows too. Its path is what the app bar resolves the
      // refresh target from, so a selection left at the old location would
      // send the next update back there and duplicate the folder — the very
      // thing resolving the destination from the novel's physical parent
      // exists to prevent.
      operation: (container) async {
        // Release per-folder DB handles BEFORE moving so an open SQLite file
        // does not block the rename (Windows holds an exclusive lock).
        // Awaiting the close is required: a bare ref.invalidate is fire-and-
        // forget and would race the file operation.
        await releaseFolderDbHandles(
          dir.path,
          read: container.read,
          invalidate: container.invalidate,
        );
        return service.moveDirectory(dir.path, destination);
      },
      failureMessage: (e) => e is DirectoryOpException
          ? _directoryOpMessage(l10n, e)
          : l10n.common_errorPrefix(e.toString()),
    );
  }

  /// Runs [operation], which moves or deletes the folder at [path], with the
  /// browser and the reader out of that folder, and then reopens what was
  /// open at the location [operation] returns; null means the folder is gone.
  ///
  /// A failure is shown as [failureMessage] says, and what was open reopens
  /// where it was, unless the folder no longer [survives].
  ///
  /// Nothing else is accepted meanwhile: the listing shows the parent folder,
  /// and entering the novel from there would put its old path back in use.
  Future<void> _outsideFolder(
    BuildContext context,
    String path, {
    required Future<String?> Function(ProviderContainer container) operation,
    required String Function(Object error) failureMessage,
    bool Function()? survives,
  }) async {
    // Taken now, and not `ref`: the panel can go away before this is over (a
    // drawer closes, the layout changes), and the rest must happen anyway.
    final container = ProviderScope.containerOf(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context, rootNavigator: true);
    final barrier = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black26,
      builder: (_) => const PopScope(canPop: false, child: SizedBox.shrink()),
    );
    unawaited(navigator.push(barrier));

    final (:leave, :reopenAt) = _departure(container, path);
    String? location;
    try {
      await leave();
      location = await operation(container);
    } catch (e) {
      if (survives?.call() ?? true) location = path;
      if (messenger.mounted) {
        messenger.showSnackBar(SnackBar(content: Text(failureMessage(e))));
      }
    } finally {
      if (barrier.isActive) navigator.removeRoute(barrier);
      if (location != null) reopenAt(location);
      invalidateEpisodeListings(container.invalidate);
    }
  }

  /// How to take the browser and the reader out of the folder at [path], and
  /// how to put them back.
  ///
  /// `leave` completes once nothing in the folder is in use. The listing and
  /// the open episode watch the databases in their folder. Closing those
  /// under them only makes them open the files again, at the old path: that
  /// locks the folder on Windows, and creating the database also recreates a
  /// folder that has just gone.
  ///
  /// `reopenAt` reopens what was open, given where the folder now is. It
  /// leaves alone what has been opened in the meantime.
  ({Future<void> Function() leave, void Function(String location) reopenAt})
  _departure(ProviderContainer container, String path) {
    bool holds(String? other) =>
        other != null && (p.equals(path, other) || p.isWithin(path, other));

    final directory = container.read(currentDirectoryProvider);
    final episode = container.read(selectedFileProvider);
    final leavesDirectory = holds(directory);
    final leavesEpisode = holds(episode?.path);
    final parent =
        getParentDirectory(
          path,
          libraryPath: container.read(libraryPathProvider),
        ) ??
        p.dirname(path);
    // Where leaving has put the browser so far: it can fail before it moves.
    var leftAt = directory;

    Future<void> leave() async {
      if (!leavesDirectory && !leavesEpisode) return;
      // The episode first: leaving the directory drops its handles, and the
      // text viewer, which stops watching when it next builds, would open
      // them again. Closing the episode also stops its playback, whose
      // shutdown still writes to the audio database. Playback of an episode
      // elsewhere goes on. Without a session nothing has been played.
      if (leavesEpisode) {
        container.read(selectedFileProvider.notifier).clear();
        await WidgetsBinding.instance.endOfFrame;
        if (container.read(ttsPlaybackSessionProvider.exists)) {
          await container.read(ttsPlaybackSessionProvider).ended;
        }
      }
      if (leavesDirectory) {
        container.read(currentDirectoryProvider.notifier).setDirectory(parent);
        leftAt = parent;
      }
      // The caller releases the handles of [path] itself.
      for (final folder in {
        if (leavesDirectory) directory!,
        if (leavesEpisode) p.dirname(episode!.path),
      }) {
        if (p.equals(folder, path)) continue;
        await releaseFolderDbHandles(
          folder,
          read: container.read,
          invalidate: container.invalidate,
        );
      }
    }

    void reopenAt(String location) {
      // Both or neither: an episode reopened beside a folder the reader has
      // since entered would act on that folder's novel.
      final undisturbed =
          container.read(currentDirectoryProvider) == leftAt &&
          container.read(selectedFileProvider)?.path ==
              (leavesEpisode ? null : episode?.path);
      if (!undisturbed) return;

      String moved(String from) => followedCurrentDirectory(
        currentDir: from,
        sourcePath: path,
        newSourcePath: location,
      )!;
      if (leavesDirectory) {
        container
            .read(currentDirectoryProvider.notifier)
            .setDirectory(moved(directory!));
      }
      if (leavesEpisode) {
        container
            .read(selectedFileProvider.notifier)
            .rebase(FileEntry(name: episode!.name, path: moved(episode.path)));
      }
    }

    return (leave: leave, reopenAt: reopenAt);
  }

  void _showDeleteFolderConfirmation(BuildContext context, DirectoryEntry dir) {
    final l10n = AppLocalizations.of(context)!;
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.fileBrowser_deleteFolderTitle),
        content: Text(
          l10n.fileBrowser_deleteFolderConfirmation(dir.displayName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(l10n.common_deleteButton),
          ),
        ],
      ),
    ).then((confirmed) async {
      if (confirmed != true) return;
      try {
        await releaseFolderDbHandles(
          dir.path,
          read: ref.read,
          invalidate: ref.invalidate,
        );
        await ref
            .read(fileSystemServiceProvider)
            .deleteEmptyDirectory(dir.path);
        if (!context.mounted) return;
        invalidateEpisodeListings(ref.invalidate);
      } on DirectoryOpException catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_directoryOpMessage(l10n, e))));
      }
    });
  }

  void _showRenameFolderDialog(BuildContext context, DirectoryEntry dir) {
    final l10n = AppLocalizations.of(context)!;
    showDialog<String>(
      context: context,
      builder: (_) => NewFolderDialog(
        title: l10n.fileBrowser_renameFolderTitle,
        initialName: dir.name,
        confirmLabel: l10n.common_changeButton,
      ),
    ).then((newName) async {
      if (newName == null || newName.isEmpty || newName == dir.name) return;
      try {
        // Renaming changes the folder's absolute path, so release any per-
        // folder DB handles bound to the old path first (awaited close, not a
        // fire-and-forget invalidate).
        await releaseFolderDbHandles(
          dir.path,
          read: ref.read,
          invalidate: ref.invalidate,
        );
        final renamed = await ref
            .read(fileSystemServiceProvider)
            .renameDirectory(dir.path, newName);
        if (!context.mounted) return;
        // The open episode follows the rename, exactly as it follows a move:
        // its path is what the reading context resolves from, so a selection
        // left at the old name would list a folder that is no longer there.
        _followOpenEpisode(from: dir.path, to: renamed.path);
        invalidateEpisodeListings(ref.invalidate);
      } on DirectoryOpException catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_directoryOpMessage(l10n, e))));
      }
    });
  }

  /// Rebases the open episode's path when the folder holding it is moved or
  /// renamed, so the reading context keeps resolving to where it now lives.
  ///
  /// Deleting clears the selection instead — there is nothing left to read.
  void _followOpenEpisode({required String from, required String to}) {
    final selected = ref.read(selectedFileProvider);
    final followed = followedCurrentDirectory(
      currentDir: selected?.path,
      sourcePath: from,
      newSourcePath: to,
    );
    if (followed == null) return;
    ref
        .read(selectedFileProvider.notifier)
        .rebase(FileEntry(name: selected!.name, path: followed));
  }

  /// Refreshes a novel the reader is not necessarily looking at.
  ///
  /// The tile carries the novel folder's absolute path, so the destination is
  /// its parent directory: a novel kept in an organizational subfolder updates
  /// in place instead of being duplicated at the library root.
  void _startRefresh(BuildContext context, DirectoryEntry dir) {
    startNovelRefresh(
      context,
      ref,
      RefreshTarget(
        folderName: dir.name,
        parentPath: p.dirname(dir.path),
        title: dir.displayName,
      ),
    );
  }

  void _showRenameTitleDialog(BuildContext context, DirectoryEntry dir) {
    showDialog<String>(
      context: context,
      builder: (_) => RenameTitleDialog(currentTitle: dir.displayName),
    ).then((newTitle) async {
      if (newTitle == null || newTitle.isEmpty) return;
      if (newTitle == dir.displayName) return;
      try {
        final repository = ref.read(novelRepositoryProvider);
        await repository.updateTitle(dir.name, newTitle);
        ref.invalidate(allNovelsProvider);
        invalidateEpisodeListings(ref.invalidate);
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(
                context,
              )!.fileBrowser_renameFailed(e.toString()),
            ),
          ),
        );
      }
    });
  }

  void _showDeleteConfirmation(BuildContext context, DirectoryEntry dir) {
    showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.fileBrowser_deleteNovelTitle),
        content: Text(
          AppLocalizations.of(
            context,
          )!.fileBrowser_deleteNovelConfirmation(dir.displayName),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(AppLocalizations.of(context)!.common_cancelButton),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: Colors.red),
            child: Text(AppLocalizations.of(context)!.common_deleteButton),
          ),
        ],
      ),
    ).then((confirmed) async {
      if (confirmed != true || !context.mounted) return;
      final l10n = AppLocalizations.of(context)!;
      await _outsideFolder(
        context,
        dir.path,
        operation: (container) async {
          final deleteService = await container.read(
            novelDeleteServiceProvider.future,
          );
          await deleteService.delete(dir.name, dir.path);
          container.invalidate(allNovelsProvider);
          // The delete removed the novel's reference-source relations; anyone
          // holding the old list must not go on seeing them.
          container.invalidate(novelReferenceRelationsProvider);
          return null;
        },
        failureMessage: (e) => l10n.fileBrowser_deleteFailed(e.toString()),
        survives: () => Directory(dir.path).existsSync(),
      );
    });
  }

  void _navigateToParent(String currentDir) {
    final libraryPath = ref.read(libraryPathProvider);
    final parent = getParentDirectory(currentDir, libraryPath: libraryPath);
    if (parent != null) {
      // Cleared for the same reason as the folder tile's onTap; see there.
      ref.read(currentDirectoryProvider.notifier).setDirectory(parent);
      ref.read(selectedFileProvider.notifier).clear();
    }
  }
}

/// A compact reading-progress indicator shown under a novel folder's title:
/// a thin bar plus a small `read / total` label. Both numbers come from
/// [ReadingProgressBadge] (denominator = `episode_count`, numerator = current
/// position; 0 = unread).
class _ReadingProgressBar extends StatelessWidget {
  final ReadingProgressBadge badge;

  const _ReadingProgressBar({required this.badge});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: badge.fraction,
              minHeight: 4,
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          '${badge.read} / ${badge.total}',
          style: theme.textTheme.bodySmall,
        ),
        if (badge.hasNewEpisodes) ...[
          const SizedBox(width: 6),
          const _NewEpisodesMark(),
        ],
      ],
    );
  }
}

/// The small "new episodes" chip next to a novel's `read / total`, shown when
/// the last update check saw more episodes than were downloaded. Only that
/// there is something new — never how many.
class _NewEpisodesMark extends StatelessWidget {
  const _NewEpisodesMark();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.tertiaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        AppLocalizations.of(context)!.updateCheck_newBadge,
        style: Theme.of(
          context,
        ).textTheme.labelSmall?.copyWith(color: colors.onTertiaryContainer),
      ),
    );
  }
}
