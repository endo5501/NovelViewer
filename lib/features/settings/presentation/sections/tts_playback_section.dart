import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:novel_viewer/features/tts/providers/tts_settings_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// The read-aloud settings that do not depend on the engine.
class TtsPlaybackSection extends ConsumerWidget {
  const TtsPlaybackSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    return SwitchListTile(
      title: Text(l10n.settings_ttsContinuousPlayback),
      subtitle: Text(l10n.settings_ttsContinuousPlaybackDescription),
      value: ref.watch(ttsContinuousPlaybackProvider),
      onChanged: ref.read(ttsContinuousPlaybackProvider.notifier).set,
    );
  }
}
