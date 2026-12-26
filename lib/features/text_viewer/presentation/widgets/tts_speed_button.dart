import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'package:novel_viewer/features/tts/domain/tts_playback_speed.dart';
import 'package:novel_viewer/features/tts/providers/tts_playback_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// Shows the read-aloud speed and opens the menu to change it.
class TtsSpeedButton extends ConsumerWidget {
  const TtsSpeedButton({super.key});

  static String _label(double speed) => '${speed}x';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FloatingActionButton.small(
      onPressed: () => _choose(context, ref),
      tooltip: AppLocalizations.of(context)!.textViewer_playbackSpeedTooltip,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: FittedBox(
          child: Text(_label(ref.watch(ttsPlaybackSpeedProvider))),
        ),
      ),
    );
  }

  /// The button is replaced when playback goes on into another episode, which
  /// may happen while the menu is open. So the menu is not tied to it, as a
  /// [PopupMenuButton]'s is, and nothing of it is used once the menu is up.
  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final speed = ref.read(ttsPlaybackSpeedProvider.notifier);
    final openMenu = ref.read(ttsSpeedMenuProvider.notifier);
    final menuKey = GlobalKey();
    final current = ref.read(ttsPlaybackSpeedProvider);

    openMenu.set(menuKey);
    final double? chosen;
    try {
      chosen = await showMenu<double>(
        context: context,
        position: _above(context),
        items: [
          for (final option in ttsPlaybackSpeeds.reversed)
            PopupMenuItem(
              value: option,
              child: Semantics(
                key: option == ttsPlaybackSpeeds.first ? menuKey : null,
                selected: option == current,
                child: Row(
                  children: [
                    SizedBox(
                      width: 32,
                      child: option == current
                          ? const Icon(Icons.check, size: 20)
                          : null,
                    ),
                    Text(_label(option)),
                  ],
                ),
              ),
            ),
        ],
      );
    } finally {
      openMenu.set(null);
    }
    if (chosen != null) await speed.set(chosen);
  }

  /// Where the menu ends just above the button, so that the buttons stay in
  /// sight. The menu keeps itself on the screen where there is no room.
  static RelativeRect _above(BuildContext context) {
    final button = context.findRenderObject()! as RenderBox;
    final overlay =
        Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
    final rect =
        button.localToGlobal(Offset.zero, ancestor: overlay) & button.size;
    final height =
        ttsPlaybackSpeeds.length * kMinInteractiveDimension +
        2 * kMaterialListPadding.top;
    return RelativeRect.fromRect(
      Rect.fromLTWH(rect.left, rect.top - height, rect.width, height),
      Offset.zero & overlay.size,
    );
  }
}
