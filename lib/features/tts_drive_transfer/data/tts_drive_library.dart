import '../../progress_sync/data/drive_app_data_client.dart';
import '../domain/drive_names.dart';
import '../domain/tts_drive_manifest.dart';

/// One novel's TTS audio on Drive.
class TtsDriveNovelSummary {
  final String novelId;
  final String? title;
  final int episodeCount;
  final int totalBytes;
  final DateTime lastWrittenAt;

  const TtsDriveNovelSummary({
    required this.novelId,
    required this.title,
    required this.episodeCount,
    required this.totalBytes,
    required this.lastWrittenAt,
  });
}

class TtsDriveOverview {
  final List<TtsDriveNovelSummary> novels;

  const TtsDriveOverview(this.novels);

  int get totalBytes => novels.fold(0, (sum, n) => sum + n.totalBytes);
}

/// The TTS audio on Drive across novels: what the sync section's
/// "音声の管理" shows and deletes, including novels no longer on this device.
class TtsDriveLibrary {
  TtsDriveLibrary(this._drive);

  final DriveFiles _drive;

  /// Every novel with a version on Drive, sorted by id, from one listing of
  /// the manifests' appProperties.
  Future<TtsDriveOverview> overview() async {
    final latest = <(String, int), TtsDriveManifestSummary>{};
    for (final file in await _drive.list(TtsDriveNames.allManifestsQuery())) {
      final summary = TtsDriveManifestSummary.fromFile(file);
      if (summary == null) continue;
      final key = (summary.novelId, summary.episode);
      final known = latest[key];
      if (known == null || summary.writtenAt.isAfter(known.writtenAt)) {
        latest[key] = summary;
      }
    }
    final byNovel = <String, List<TtsDriveManifestSummary>>{};
    for (final summary in latest.values) {
      (byNovel[summary.novelId] ??= []).add(summary);
    }
    final novels = [
      for (final MapEntry(key: novelId, value: episodes) in byNovel.entries)
        TtsDriveNovelSummary(
          novelId: novelId,
          title: episodes
              .map((e) => e.title)
              .firstWhere((t) => t != null, orElse: () => null),
          episodeCount: episodes.length,
          totalBytes: episodes.fold(0, (sum, e) => sum + e.totalBytes),
          lastWrittenAt: episodes
              .map((e) => e.writtenAt)
              .reduce((a, b) => a.isAfter(b) ? a : b),
        ),
    ]..sort((a, b) => a.novelId.compareTo(b.novelId));
    return TtsDriveOverview(novels);
  }

  /// Deletes [episodes] of [novelId] from Drive: their manifests and MP3s.
  /// Leaves this device's audio alone.
  Future<void> deleteEpisodes(String novelId, List<int> episodes) async {
    for (final episode in episodes) {
      final manifests = TtsDriveNames.manifestsOf(
        await _drive.list(TtsDriveNames.episodeManifestQuery(novelId, episode)),
        novelId,
      ).where((f) => TtsDriveNames.parseManifest(f.name)!.episode == episode);
      // Manifests first: an MP3 left by a failure here is unreferenced and
      // harmless, but a manifest left naming deleted MP3s cannot be read.
      for (final file in manifests) {
        await _drive.delete(file.id);
      }
      final audio = TtsDriveNames.audioOf(
        await _drive.list(TtsDriveNames.episodeAudioQuery(novelId, episode)),
        novelId,
        episode,
      );
      for (final file in audio) {
        await _drive.delete(file.id);
      }
    }
  }

  /// Deletes every version and MP3 of [novelId] from Drive.
  Future<void> deleteNovel(String novelId) async {
    final manifests = TtsDriveNames.manifestsOf(
      await _drive.list(TtsDriveNames.novelManifestsQuery(novelId)),
      novelId,
    );
    for (final file in manifests) {
      await _drive.delete(file.id);
    }
    final audio = TtsDriveNames.audioOfNovel(
      await _drive.list(TtsDriveNames.novelAudioQuery(novelId)),
      novelId,
    );
    for (final file in audio) {
      await _drive.delete(file.id);
    }
  }
}
