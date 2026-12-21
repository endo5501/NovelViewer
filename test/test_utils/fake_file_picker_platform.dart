import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';

/// A [FilePickerPlatform] that answers without showing a dialog.
///
/// Like the macOS and Windows implementations, [saveFile] writes the bytes it
/// is given to the chosen path before it answers, so an existing file there is
/// already replaced by the time the caller hears about the path.
class FakeFilePickerPlatform extends FilePickerPlatform {
  FakeFilePickerPlatform({this.picked = const [], this.savePath, this.onSave});

  /// Installs this picker for the running test only.
  void install() {
    final previous = FilePickerPlatform.instance;
    FilePickerPlatform.instance = this;
    addTearDown(() => FilePickerPlatform.instance = previous);
  }

  /// The paths the reader picks; empty when the picker is closed.
  final List<String> picked;

  /// The path the reader saves under; null when the dialog is cancelled.
  final String? savePath;

  /// Runs while the save dialog is open.
  final void Function()? onSave;

  List<String>? offeredExtensions;
  int saveDialogs = 0;
  String? offeredFileName;
  List<String>? darwinSaveExtensions;
  List<String>? windowsSaveExtensions;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    offeredExtensions = allowedExtensions;
    return [for (final path in picked) _PickedFile(path)];
  }

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saveDialogs++;
    offeredFileName = fileName;
    darwinSaveExtensions = darwinOptions.saveExtensions;
    windowsSaveExtensions = windowsOptions.saveExtensions;
    onSave?.call();
    final path = savePath;
    if (path == null) return null;
    await File(path).writeAsBytes(bytes);
    return Uri.file(path);
  }
}

base class _PickedFile extends PlatformFile {
  _PickedFile(this._path);

  final String _path;

  @override
  Uri get uri => Uri.file(_path);

  @override
  String get name => uri.pathSegments.last;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
