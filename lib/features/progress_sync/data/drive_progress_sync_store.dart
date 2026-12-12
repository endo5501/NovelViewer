import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';

import '../domain/device_progress.dart';
import '../domain/device_progress_codec.dart';
import 'drive_app_data_client.dart';
import 'progress_sync_store.dart';

export 'drive_app_data_client.dart'
    show AccessTokenSource, DriveHttpException, ProgressSyncHttpException;

final _log = Logger('progress_sync');

/// Remembers the Drive file id of this device's own file between runs, so a
/// write is one request instead of a search and a write.
abstract class DriveFileIdStore {
  Future<String?> read();
  Future<void> write(String? id);
}

/// [ProgressSyncStore] on the Drive appDataFolder: a space only this app's
/// Cloud project can see, reached with the `drive.appdata` scope (design D1).
class DriveProgressSyncStore implements ProgressSyncStore {
  static const _filePrefix = 'device-';
  static const _mimeType = 'application/json';

  final DriveAppDataClient _drive;
  final DriveFileIdStore _fileIds;

  /// Fails on the first error rather than retrying: a failed sync is tried
  /// again at the next trigger.
  DriveProgressSyncStore({
    required http.Client client,
    required AccessTokenSource tokens,
    required DriveFileIdStore fileIds,
  }) : _drive = DriveAppDataClient(
         client: client,
         tokens: tokens,
         retry: DriveRetryPolicy.none,
       ),
       _fileIds = fileIds;

  static String fileNameFor(String deviceId) => '$_filePrefix$deviceId.json';

  @override
  Future<List<DeviceProgress>> fetchAll({String? exceptDeviceId}) async {
    final skip = exceptDeviceId == null ? null : fileNameFor(exceptDeviceId);
    final files = [
      for (final file in await _drive.list("name contains '$_filePrefix'"))
        if (file.name != skip) file,
    ];
    final devices = await Future.wait(files.map(_read));
    return [for (final device in devices) ?device];
  }

  /// One device's file, or null when this build cannot read it.
  Future<DeviceProgress?> _read(DriveFile file) async {
    final bytes = await _drive.download(file.id);
    try {
      return decodeDeviceProgress(utf8.decode(bytes));
    } on FormatException catch (e, st) {
      _log.warning('Skipping unreadable progress file ${file.name}', e, st);
      return null;
    }
  }

  @override
  Future<void> writeOwn(DeviceProgress own) async {
    final body = Uint8List.fromList(utf8.encode(encodeDeviceProgress(own)));
    final known = await _fileIds.read();
    if (known != null && await _update(known, body)) return;

    final name = fileNameFor(own.deviceId);
    final found = await _drive.list("name = '$name'");
    if (found.isNotEmpty && await _update(found.first.id, body)) {
      await _fileIds.write(found.first.id);
      return;
    }
    await _fileIds.write(await _drive.create(name, body, mimeType: _mimeType));
  }

  /// Uploads [body] over file [id]; false when that file no longer exists.
  Future<bool> _update(String id, Uint8List body) async {
    try {
      await _drive.update(id, body, mimeType: _mimeType);
      return true;
    } on DriveHttpException catch (e) {
      if (e.statusCode == 404) return false;
      rethrow;
    }
  }
}
