import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/tts/providers/irodori_model_download_providers.dart';
import 'package:novel_viewer/l10n/app_localizations.dart';

/// Irodori-TTS settings: the model download. Owns no state itself, so the
/// settings dialog shell stays free of Irodori-specific controllers.
class IrodoriSettingsSection extends ConsumerWidget {
  const IrodoriSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return const Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [_IrodoriModelDownloadSection(), _IrodoriLegacyAssetsNotice()],
    );
  }
}

/// Offers to reclaim the pre-GGUF safetensors assets.
///
/// Detection and the byte total are shown by the app; the deletion itself
/// stays an explicit user action because 2.9 GB is not recoverable and the
/// files may still be used elsewhere.
class _IrodoriLegacyAssetsNotice extends ConsumerWidget {
  const _IrodoriLegacyAssetsNotice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final legacy = ref.watch(irodoriLegacyAssetsProvider);
    // Keyed off presence, not size: a directory left empty by a partial
    // delete frees 0 bytes but must stay reachable for cleanup.
    if (!legacy.present) return const SizedBox.shrink();

    // Decimal GB, matching how the model sizes are quoted everywhere else
    // (the legacy assets total 2,904,288,926 bytes = 2.90 GB).
    final gb = (legacy.bytes / 1000000000).toStringAsFixed(2);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${l10n.settings_irodoriLegacyAssetsFound} ($gb GB)'),
          const SizedBox(height: 4),
          OutlinedButton(
            key: const Key('irodori_delete_legacy_assets'),
            onPressed: () => _confirmAndDelete(context, ref, l10n, gb),
            child: Text(l10n.settings_irodoriLegacyAssetsDelete),
          ),
        ],
      ),
    );
  }

  /// Deleting ~2.9 GB is not reversible, so a single mis-tap must not do it.
  Future<void> _confirmAndDelete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    String gb,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const Key('irodori_delete_legacy_confirm_dialog'),
        title: Text(l10n.settings_irodoriLegacyAssetsDelete),
        content: Text('${l10n.settings_irodoriLegacyAssetsConfirm} ($gb GB)'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.common_cancelButton),
          ),
          TextButton(
            key: const Key('irodori_delete_legacy_confirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settings_irodoriLegacyAssetsDelete),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(irodoriModelDownloadProvider.notifier).deleteLegacyAssets();
  }
}

class _IrodoriModelDownloadSection extends ConsumerWidget {
  const _IrodoriModelDownloadSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final downloadState = ref.watch(irodoriModelDownloadProvider);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: switch (downloadState) {
        IrodoriModelDownloadIdle() => ElevatedButton.icon(
          icon: const Icon(Icons.download),
          label: Text(l10n.settings_modelDataDownload),
          onPressed: () {
            ref.read(irodoriModelDownloadProvider.notifier).startDownload();
          },
        ),
        IrodoriModelDownloadDownloading(:final currentFile, :final progress) =>
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(currentFile),
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress),
              if (progress != null)
                Text('${(progress * 100).toStringAsFixed(1)}%'),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  ref
                      .read(irodoriModelDownloadProvider.notifier)
                      .cancelDownload();
                },
                child: Text(l10n.common_cancelButton),
              ),
            ],
          ),
        IrodoriModelDownloadCompleted(:final modelsDir) => Row(
          children: [
            Icon(
              Icons.check_circle,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${l10n.settings_irodoriDownloaded}${modelsDir != null ? '\n$modelsDir' : ''}',
              ),
            ),
          ],
        ),
        IrodoriModelDownloadError(:final message) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              message,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
            const SizedBox(height: 8),
            ElevatedButton(
              onPressed: () {
                ref.read(irodoriModelDownloadProvider.notifier).startDownload();
              },
              child: Text(l10n.settings_retryButton),
            ),
          ],
        ),
      },
    );
  }
}
