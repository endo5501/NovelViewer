import 'dart:async';
import 'dart:io';

/// A file whose write waits for [release], as on a busy disk.
class HeldFile implements File {
  HeldFile(
    this._file, {
    required this.writing,
    required this.release,
    this.deleting,
    this.releaseDelete,
  });

  final File _file;
  final Completer<void> writing;
  final Future<void> release;
  final Completer<void>? deleting;
  final Future<void>? releaseDelete;

  @override
  Future<File> writeAsBytes(
    List<int> bytes, {
    FileMode mode = FileMode.write,
    bool flush = false,
  }) async {
    if (!writing.isCompleted) writing.complete();
    await release;
    return _file.writeAsBytes(bytes, mode: mode, flush: flush);
  }

  @override
  Future<bool> exists() => _file.exists();

  @override
  Future<FileSystemEntity> delete({bool recursive = false}) async {
    if (deleting?.isCompleted == false) deleting!.complete();
    await releaseDelete;
    return _file.delete(recursive: recursive);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
