import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/episode_source_page/presentation/open_episode_source.dart';
import 'package:novel_viewer/features/episode_source_page/providers/episode_source_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// What the reader finds past the end of the last downloaded episode: a way to
/// its page, where they can leave the author a cheer or a rating.
///
/// Belongs directly in a [Stack] over the text, so that it moves neither the
/// pages nor the scroll extent. Only the panel itself takes pointers.
class EpisodeEndPanel extends ConsumerWidget {
  const EpisodeEndPanel({super.key, required this.onClose});

  final VoidCallback onClose;

  /// Keeps the panel above the reading controls and the page number, which
  /// share the bottom edge of the text.
  static const _bottomClearance = 64.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Gone on its own when a refresh has brought more episodes meanwhile.
    final source = ref.watch(episodeEndSourceProvider);
    if (source == null) return const SizedBox.shrink();

    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Positioned(
      left: 8,
      right: 8,
      bottom: _bottomClearance + MediaQuery.paddingOf(context).bottom,
      child: Center(
        child: Material(
          color: theme.colorScheme.surfaceContainerHighest,
          elevation: 3,
          borderRadius: BorderRadius.circular(12),
          // The keys go on turning pages after a button is pressed.
          child: ExcludeFocus(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          l10n.episodeSource_lastEpisode,
                          style: theme.textTheme.bodyMedium,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 4),
                        FilledButton.tonalIcon(
                          onPressed: () => openEpisodeSource(context, ref),
                          icon: const Icon(Icons.open_in_new),
                          label: Text(
                            l10n.episodeSource_openOnHost(source.host),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onClose,
                    icon: const Icon(Icons.close),
                    tooltip: l10n.common_closeButton,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
