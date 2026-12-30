import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/shared/presentation/open_page_in_browser.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';

final _log = Logger('episode_source_page');

/// Opens the source page of the episode being read.
Future<void> openEpisodeSource(BuildContext context, WidgetRef ref) async {
  // Everything the widget is needed for, before the wait.
  final navigator = Navigator.of(context, rootNavigator: true);
  final failureMessage = AppLocalizations.of(context)!.episodeSource_openFailed;
  final open = ref.read(openInBrowserProvider);

  final page = await ref.read(resolveEpisodeSourceProvider)();
  if (page == null) return;
  await openPageInBrowser(
    navigator,
    open: open,
    page: page,
    failureMessage: failureMessage,
    log: _log,
  );
}
