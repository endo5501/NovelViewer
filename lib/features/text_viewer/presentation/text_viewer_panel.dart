import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/text_content_renderer.dart';
import 'package:novel_viewer/features/text_viewer/presentation/widgets/tts_controls_bar.dart';
import 'package:novel_viewer/features/text_viewer/providers/text_viewer_providers.dart';
import 'package:novel_viewer/features/tts/providers/tts_availability_provider.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// Shell that lays out the text viewer: file content rendering on top,
/// TTS controls bar overlaid in the bottom-right where the platform supports
/// TTS at all. Owns no scroll, controller,
/// or rendering state — those live inside `TextContentRenderer` and
/// `TtsControlsBar` respectively. Horizontal-mode episode navigation has no
/// on-screen buttons: it is driven by cursor keys / mouse wheel at the scroll
/// boundaries, handled inside `TextContentRenderer`.
class TextViewerPanel extends ConsumerWidget {
  const TextViewerPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contentAsync = ref.watch(fileContentProvider);

    return contentAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Center(
        child: Text(
          AppLocalizations.of(context)!.common_errorPrefix(error.toString()),
        ),
      ),
      data: (content) {
        if (content == null) {
          return Center(
            child: Text(
              AppLocalizations.of(context)!.textViewer_selectFilePrompt,
            ),
          );
        }
        // The controls bar is omitted, not disabled, where TTS cannot run:
        // every control it owns leads to a native library that is not there.
        final ttsSupported = ref.watch(ttsSupportedProvider);
        return Stack(
          children: [
            TextContentRenderer(content: content),
            if (ttsSupported)
              Positioned(
                // Both sides, so that the bar knows how wide it may be.
                left: 8,
                right: 8,
                // Clear of the home indicator. Only the bar moves: insetting
                // the text as well would change how it is paginated.
                bottom: 8 + MediaQuery.paddingOf(context).bottom,
                child: Align(
                  alignment: Alignment.bottomRight,
                  child: TtsControlsBar(content: content),
                ),
              ),
          ],
        );
      },
    );
  }
}
