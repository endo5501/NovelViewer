import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';
import 'package:novel_viewer/shared/providers/external_browser_provider.dart';

/// Opens [page] with [open] and, when that fails, logs it to [log] and shows
/// [failureMessage].
///
/// [navigator] is to be taken before anything is awaited: the widget that
/// asked can go away meanwhile (a drawer closes), and a failure must still be
/// shown.
Future<void> openPageInBrowser(
  NavigatorState navigator, {
  required OpenInBrowser open,
  required Uri page,
  required String failureMessage,
  required Logger log,
}) async {
  var opened = false;
  try {
    opened = await open(page);
    if (!opened) log.warning('Nothing opened $page');
  } catch (e, stack) {
    log.warning('Failed to open $page', e, stack);
  }
  if (opened || !navigator.mounted) return;
  // Not a snack bar: a drawer would cover it.
  await showDialog<void>(
    context: navigator.context,
    builder: (dialogContext) => AlertDialog(
      content: Text(failureMessage),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(AppLocalizations.of(dialogContext)!.common_closeButton),
        ),
      ],
    ),
  );
}
