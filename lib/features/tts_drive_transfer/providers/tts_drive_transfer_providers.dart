import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../shared/database/folder_db_key.dart';
import '../../file_browser/providers/file_browser_providers.dart';
import '../../progress_sync/data/drive_app_data_client.dart';
import '../../progress_sync/data/oauth/progress_sync_auth.dart';
import '../../progress_sync/providers/progress_sync_config_providers.dart';
import '../../progress_sync/providers/progress_sync_providers.dart';
import '../../tts/data/tts_audio_repository.dart';
import '../../tts/providers/tts_audio_database_provider.dart';
import '../../tts/providers/tts_audio_state_provider.dart';
import '../../tts/providers/tts_playback_providers.dart';
import '../../tts/providers/tts_settings_providers.dart';
import '../data/local_episode_index.dart';
import '../data/segment_audio_worker.dart';
import '../data/tts_drive_library.dart';
import '../data/tts_drive_transfer_service.dart';
import '../domain/episode_transfer_state.dart';

/// Whether the TTS audio transfer is offered, and in what state.
enum TtsDriveAccess {
  /// A build without sync, or signed out: no entry point is shown.
  hidden,
  signedIn,

  /// Entry points stay; using them says to sign in again.
  needsReauth;

  bool get isShown => this != hidden;
}

final ttsDriveAccessProvider = Provider<TtsDriveAccess>((ref) {
  if (!ref.watch(progressSyncAvailableProvider)) return TtsDriveAccess.hidden;
  return switch (ref.watch(syncAccountStateProvider).status) {
    SyncAccountStatus.signedOut => TtsDriveAccess.hidden,
    SyncAccountStatus.signedIn => TtsDriveAccess.signedIn,
    SyncAccountStatus.needsReauth => TtsDriveAccess.needsReauth,
  };
});

/// Whether a novel folder can take part. A generic-web collection's folder
/// name differs per device, so the same novel cannot be matched across them.
bool ttsDriveCoversFolder(String folderName) => !folderName.startsWith('web_');

class _SignedOutTokens implements AccessTokenSource {
  const _SignedOutTokens();

  @override
  Future<String> accessToken({bool forceRefresh = false}) =>
      Future.error(const SyncNotSignedIn());
}

/// appDataFolder, with the retries a transfer of many files needs.
final ttsDriveFilesProvider = Provider<DriveFiles>(
  (ref) => DriveAppDataClient(
    client: ref.watch(syncHttpClientProvider),
    tokens: ref.watch(progressSyncAuthProvider) ?? const _SignedOutTokens(),
  ),
);

final ttsDriveLibraryProvider = Provider<TtsDriveLibrary>(
  (ref) => TtsDriveLibrary(ref.watch(ttsDriveFilesProvider)),
);

/// The MP3 worker, spawned on first use and kept for the session: an idle
/// isolate, against loading LAME again for each screen.
final segmentAudioCodecProvider = FutureProvider<SegmentAudioCodec>((
  ref,
) async {
  final worker = await SegmentAudioWorker.spawn();
  ref.onDispose(worker.dispose);
  return worker;
});

/// Finds a novel's folder in the library by its id (the folder name), or
/// null when it is not on this device.
final ttsDriveNovelFolderProvider =
    Provider<Future<String?> Function(String novelId)>(
      (ref) =>
          (novelId) => findNovelFolder(ref.read(libraryPathProvider), novelId),
    );

/// Makes the transfer service for one novel folder.
typedef TtsDriveServiceFactory =
    Future<TtsDriveNovelTransfers> Function({
      required String folderPath,
      required String? title,
    });

final ttsDriveServiceFactoryProvider = Provider<TtsDriveServiceFactory>((ref) {
  return ({required folderPath, required title}) async {
    final codec = await ref.read(segmentAudioCodecProvider.future);
    final db = ref.read(ttsAudioDatabaseProvider(folderDbKey(folderPath)));
    return TtsDriveTransferService(
      drive: ref.read(ttsDriveFilesProvider),
      codec: codec,
      repository: TtsAudioRepository(db),
      index: LocalEpisodeIndex.scan(folderPath),
      novelId: p.basename(folderPath),
      title: title,
      deviceName: ref.read(progressSyncDeviceNameProvider),
      activityOf: (fileName) => _activityOf(ref, p.join(folderPath, fileName)),
      voiceExists: (voice) => _voiceExists(ref, voice),
      onEpisodePulled: (fileName) {
        ref.invalidate(ttsAudioStateProvider(p.join(folderPath, fileName)));
        ref.invalidate(directoryContentsProvider);
      },
    );
  };
});

/// What this device is doing with an episode's audio. The edit dialog is
/// modal, so it cannot be open beside the management screen.
LocalAudioActivity _activityOf(Ref ref, String path) {
  if (ref.read(activeStreamingFileProvider) == path) {
    return LocalAudioActivity.generating;
  }
  final playing =
      ref.read(ttsPlaybackStateProvider) != TtsPlaybackState.stopped;
  if (playing && ref.read(selectedFileProvider)?.path == path) {
    return LocalAudioActivity.playing;
  }
  return LocalAudioActivity.idle;
}

bool _voiceExists(Ref ref, String voice) {
  final service = ref.read(voiceReferenceServiceProvider);
  final path = p.isAbsolute(voice) || service == null
      ? voice
      : service.resolveVoiceFilePath(voice);
  return File(path).existsSync();
}
