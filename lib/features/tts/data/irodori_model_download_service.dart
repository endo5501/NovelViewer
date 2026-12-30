import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import 'irodori_model.dart';
import 'model_download_utils.dart';

/// Thrown when an in-flight [IrodoriModelDownloadService.downloadModel]
/// transfer is stopped via [IrodoriModelDownloadService.cancel].
class IrodoriDownloadCancelledException implements Exception {
  const IrodoriDownloadCancelledException();

  @override
  String toString() =>
      'IrodoriDownloadCancelledException: download was cancelled';
}

/// Thrown when a downloaded Irodori GGUF's final size does not match the
/// pinned size. The mismatching file is deleted before this is thrown, so a
/// corrupt-but-complete transfer can never read as "downloaded" via [IrodoriModelDownloadService.isModelDownloaded].
class IrodoriDownloadSizeMismatchException implements Exception {
  const IrodoriDownloadSizeMismatchException(
    this.relativePath,
    this.expectedSize,
    this.actualSize,
  );

  /// POSIX-style path of the GGUF relative to the models root.
  final String relativePath;

  /// The pinned size, in bytes.
  final int expectedSize;

  /// The actual size, in bytes, of the file that was downloaded.
  final int actualSize;

  @override
  String toString() =>
      'IrodoriDownloadSizeMismatchException: $relativePath expected '
      '$expectedSize bytes but got $actualSize bytes';
}

/// Thrown when a downloaded Irodori GGUF's SHA-256 does not match the pinned
/// hash. Like a size mismatch, the file is deleted first.
class IrodoriDownloadHashMismatchException implements Exception {
  const IrodoriDownloadHashMismatchException(
    this.relativePath,
    this.expectedSha256,
    this.actualSha256,
  );

  /// POSIX-style path of the GGUF relative to the models root.
  final String relativePath;

  final String expectedSha256;
  final String actualSha256;

  @override
  String toString() =>
      'IrodoriDownloadHashMismatchException: $relativePath expected SHA-256 '
      '$expectedSha256 but got $actualSha256';
}

/// Downloads the single GGUF of [IrodoriModel] from its pinned revision and
/// checks its size and SHA-256 (`irodori-tts-model-download`).
class IrodoriModelDownloadService {
  final http.Client _client;
  final int _expectedSize;
  final String _expectedSha256;
  bool _cancelled = false;

  IrodoriModelDownloadService({
    required http.Client client,
    int expectedSize = IrodoriModel.fileSize,
    String expectedSha256 = IrodoriModel.sha256,
    Future<String> Function(String path)? hashFile,
  }) : _client = client,
       _expectedSize = expectedSize,
       _expectedSha256 = expectedSha256,
       _hashFile = hashFile ?? _sha256OfFile;

  final Future<String> Function(String path) _hashFile;

  static const _relativeGgufPath =
      '${IrodoriModel.dirName}/${IrodoriModel.fileName}';

  /// SHA-256 of the file at [path], on an isolate of its own: hashing 1.8 GB
  /// takes many seconds, which would freeze the UI on the main isolate.
  static Future<String> _sha256OfFile(String path) => Isolate.run(
    () async => (await sha256.bind(File(path).openRead()).first).toString(),
  );

  /// Suffix of a completed transfer that has not passed its checks yet. Only
  /// a file that passed takes the GGUF's own name, so a check cut short (the
  /// app killed while hashing) never leaves a file that reads as downloaded.
  static const _unverifiedSuffix = '.unverified';

  /// Directories written by the pre-GGUF safetensors layout.
  static const List<String> legacyDirNames = [
    'Irodori-TTS-600M-v3-VoiceDesign',
    'llm-jp-3-150m',
    'Semantic-DACVAE-Japanese-32dim',
  ];

  /// Stops the current (or next) [downloadModel] transfer as soon as possible.
  /// Any partial (`.part`) file being written is discarded.
  void cancel() => _cancelled = true;

  /// Absolute path of the GGUF under [modelsDir].
  String ggufPath(String modelsDir) =>
      p.join(modelsDir, IrodoriModel.dirName, IrodoriModel.fileName);

  /// Whether the model is present with its pinned size. A GGUF of a retired
  /// model, in its own directory, does not count.
  bool isModelDownloaded(String modelsDir) {
    final file = File(ggufPath(modelsDir));
    return file.existsSync() && file.lengthSync() == _expectedSize;
  }

  Future<void> downloadModel(
    String modelsDir, {
    DownloadProgressCallback? onProgress,
  }) async {
    _cancelled = false;

    final localPath = ggufPath(modelsDir);
    const fileName = IrodoriModel.fileName;

    final modelDir = Directory(p.dirname(localPath));
    if (!modelDir.existsSync()) {
      await modelDir.create(recursive: true);
    }

    // Runs before the "already downloaded" check below, so that a leftover
    // never keeps taking up space beside an intact model.
    _removeForeignGgufs(modelDir, keep: fileName);

    if (isModelDownloaded(modelsDir)) {
      onProgress?.call(fileName, 1.0);
      return;
    }

    final stagedPath = '$localPath$_unverifiedSuffix';
    try {
      await downloadFile(
        _client,
        IrodoriModel.downloadUrl,
        stagedPath,
        fileName,
        onProgress,
        shouldCancel: () => _cancelled,
      );
    } on DownloadCancelledException {
      throw const IrodoriDownloadCancelledException();
    }
    final staged = File(stagedPath);

    // A completed transfer must still match the pinned size — a truncated
    // write, or a proxy that served an HTML error page as 200, must not be
    // left in a state that reads as downloaded.
    final actualSize = staged.lengthSync();
    if (actualSize != _expectedSize) {
      staged.deleteSync();
      throw IrodoriDownloadSizeMismatchException(
        _relativeGgufPath,
        _expectedSize,
        actualSize,
      );
    }

    // Checked here, once, and not by isModelDownloaded: hashing 1.8 GB on
    // every readiness check would stall the settings screen and each start of
    // playback. The final name is what records that it passed.
    final actualSha256 = await _hashFile(stagedPath);
    // Hashing takes seconds, and the user can still cancel meanwhile.
    if (_cancelled) {
      staged.deleteSync();
      throw const IrodoriDownloadCancelledException();
    }
    if (actualSha256 != _expectedSha256) {
      staged.deleteSync();
      throw IrodoriDownloadHashMismatchException(
        _relativeGgufPath,
        _expectedSha256,
        actualSha256,
      );
    }
    await staged.rename(localPath);
  }

  /// Whether any pre-GGUF safetensors directory is still present.
  bool hasLegacyAssets(String modelsDir) =>
      legacyDirNames.any((n) => Directory(p.join(modelsDir, n)).existsSync());

  /// Total bytes occupied by the legacy safetensors directories.
  ///
  /// Used to tell the user how much deleting them would reclaim (about 2.9 GB
  /// for a full legacy install).
  int legacyAssetBytes(String modelsDir) {
    var total = 0;
    for (final name in legacyDirNames) {
      final dir = Directory(p.join(modelsDir, name));
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(recursive: true, followLinks: false)) {
        if (entity is File) total += entity.lengthSync();
      }
    }
    return total;
  }

  /// Deletes the legacy safetensors directories.
  ///
  /// Only ever called from an explicit user action: 2.9 GB is not recoverable,
  /// and the files may still be in use elsewhere, so a completed GGUF download
  /// must not trigger this on its own.
  Future<void> deleteLegacyAssets(String modelsDir) async {
    for (final name in legacyDirNames) {
      final dir = Directory(p.join(modelsDir, name));
      if (dir.existsSync()) {
        await dir.delete(recursive: true);
      }
    }
  }

  /// Removes from [dir] every `.gguf` other than [keep], and the `.part` and
  /// `.unverified` leftovers of an interrupted transfer or check.
  ///
  /// `.part` files are matched explicitly: `downloadFile` writes to
  /// `<name>.gguf.part`, which does not end in `.gguf`, so a process killed
  /// mid-transfer would otherwise strand a file nothing cleans up.
  void _removeForeignGgufs(Directory dir, {required String keep}) {
    for (final entity in dir.listSync(followLinks: false)) {
      if (entity is! File || p.basename(entity.path) == keep) continue;
      if (entity.path.endsWith('.gguf') ||
          entity.path.endsWith('.gguf.part') ||
          entity.path.endsWith('.gguf$_unverifiedSuffix') ||
          entity.path.endsWith('.gguf$_unverifiedSuffix.part')) {
        entity.deleteSync();
      }
    }
  }
}
