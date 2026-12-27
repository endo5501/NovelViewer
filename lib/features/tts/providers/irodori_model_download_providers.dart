import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novel_viewer/features/settings/providers/settings_providers.dart';
import 'package:novel_viewer/features/tts/data/irodori_model_download_service.dart';
import 'package:novel_viewer/features/tts/data/irodori_model.dart';
import 'package:novel_viewer/features/tts/providers/models_directory_provider.dart';

sealed class IrodoriModelDownloadState {
  const IrodoriModelDownloadState();
}

class IrodoriModelDownloadIdle extends IrodoriModelDownloadState {
  const IrodoriModelDownloadIdle();
}

class IrodoriModelDownloadDownloading extends IrodoriModelDownloadState {
  final String currentFile;
  final double? progress;
  const IrodoriModelDownloadDownloading({
    required this.currentFile,
    this.progress,
  });
}

class IrodoriModelDownloadCompleted extends IrodoriModelDownloadState {
  final String? modelsDir;
  const IrodoriModelDownloadCompleted({this.modelsDir});
}

class IrodoriModelDownloadError extends IrodoriModelDownloadState {
  final String message;
  const IrodoriModelDownloadError(this.message);
}

/// The size and SHA-256 a downloaded model must have. Overridable in tests, so
/// that a fixture need not hold the real gigabytes.
final irodoriExpectedFileProvider = Provider<({int size, String sha256})>(
  (ref) => (size: IrodoriModel.fileSize, sha256: IrodoriModel.sha256),
);

IrodoriModelDownloadService _serviceOf(Ref ref) {
  final expected = ref.read(irodoriExpectedFileProvider);
  return IrodoriModelDownloadService(
    client: ref.read(httpClientProvider),
    expectedSize: expected.size,
    expectedSha256: expected.sha256,
  );
}

/// Presence and size of the pre-GGUF safetensors assets.
///
/// Presence is tracked separately from the byte total: a directory left empty
/// by a partial delete reclaims 0 bytes but must still be offered for cleanup,
/// otherwise the leftovers become unreachable from inside the app.
typedef IrodoriLegacyAssets = ({bool present, int bytes});

final irodoriLegacyAssetsProvider = Provider<IrodoriLegacyAssets>((ref) {
  final modelsDir = ref.watch(modelsDirectoryPathProvider);
  if (modelsDir == null) return (present: false, bytes: 0);
  final service = _serviceOf(ref);
  return (
    present: service.hasLegacyAssets(modelsDir),
    bytes: service.legacyAssetBytes(modelsDir),
  );
});

final irodoriModelDownloadProvider =
    NotifierProvider<IrodoriModelDownloadNotifier, IrodoriModelDownloadState>(
      IrodoriModelDownloadNotifier.new,
    );

class IrodoriModelDownloadNotifier extends Notifier<IrodoriModelDownloadState> {
  late IrodoriModelDownloadService _service;

  /// Bumped on every [build]. A transfer captures the value current when it
  /// starts and drops its state writes once it no longer matches.
  ///
  /// [build] re-runs when the models directory changes, but Riverpod reuses
  /// the notifier instance, so an in-flight transfer survives the rebuild
  /// while `_service` is replaced underneath it. Without this guard the old
  /// transfer's completion would report the model as downloaded in a
  /// directory that does not hold it.
  int _generation = 0;

  /// The service owning the transfer currently on the wire, if any.
  ///
  /// Kept separate from [_service] so a cancel issued after a rebuild reaches
  /// the multi-gigabyte transfer that is actually running rather than a fresh
  /// service that owns nothing.
  IrodoriModelDownloadService? _inFlight;

  @override
  IrodoriModelDownloadState build() {
    _generation++;
    _service = _serviceOf(ref);

    final modelsDir = ref.watch(modelsDirectoryPathProvider);
    if (modelsDir == null) return const IrodoriModelDownloadIdle();

    if (_service.isModelDownloaded(modelsDir)) {
      return IrodoriModelDownloadCompleted(modelsDir: modelsDir);
    }
    return const IrodoriModelDownloadIdle();
  }

  /// Whether a transfer is on the wire right now.
  ///
  /// Read from [state] alone this would be wrong: a rebuild resets the state
  /// to idle while the transfer keeps running.
  bool get isDownloading => _inFlight != null;

  Future<void> startDownload() async {
    if (_inFlight != null) return;

    final modelsDir = ref.read(modelsDirectoryPathProvider);
    if (modelsDir == null) return;

    final generation = _generation;
    final service = _service;
    _inFlight = service;

    state = const IrodoriModelDownloadDownloading(currentFile: '', progress: 0);

    try {
      await service.downloadModel(
        modelsDir,
        onProgress: (fileName, progress) {
          if (generation != _generation) return;
          state = IrodoriModelDownloadDownloading(
            currentFile: fileName,
            progress: progress,
          );
        },
      );

      if (generation != _generation) return;
      state = IrodoriModelDownloadCompleted(modelsDir: modelsDir);
    } on IrodoriDownloadCancelledException {
      // A user-initiated cancel is not a failure: return to idle so the
      // user can simply start again without seeing an error message.
      if (generation != _generation) return;
      state = const IrodoriModelDownloadIdle();
    } on SocketException catch (e) {
      if (generation != _generation) return;
      state = IrodoriModelDownloadError('ネットワーク接続エラー: $e');
    } on HttpException catch (e) {
      if (generation != _generation) return;
      state = IrodoriModelDownloadError('サーバーエラー: $e');
    } catch (e) {
      if (generation != _generation) return;
      state = IrodoriModelDownloadError('ダウンロード中にエラー: $e');
    } finally {
      if (identical(_inFlight, service)) _inFlight = null;
    }
  }

  /// Requests the in-flight [startDownload] transfer to stop.
  void cancelDownload() {
    (_inFlight ?? _service).cancel();
  }

  /// Deletes the pre-GGUF safetensors assets.
  ///
  /// Only ever invoked from an explicit user action, after a confirmation
  /// prompt — 2.9 GB is not recoverable, and the files may still be used
  /// elsewhere.
  ///
  /// A partial failure is surfaced rather than swallowed: on Windows a
  /// memory-mapped or otherwise locked file makes `delete(recursive: true)`
  /// throw part-way through, which would otherwise escape as an unhandled
  /// async error with nothing shown to the user. The refresh runs either way
  /// so the remaining size is re-read after a partial delete.
  Future<void> deleteLegacyAssets() async {
    final modelsDir = ref.read(modelsDirectoryPathProvider);
    if (modelsDir == null) return;
    try {
      await _service.deleteLegacyAssets(modelsDir);
    } on FileSystemException catch (e) {
      state = IrodoriModelDownloadError('旧モデルデータの削除に失敗: ${e.message}');
    } catch (e) {
      state = IrodoriModelDownloadError('旧モデルデータの削除に失敗: $e');
    } finally {
      ref.invalidate(irodoriLegacyAssetsProvider);
    }
  }
}
