import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the parts of the Inno Setup script that decide which files an
/// install or update places and removes under `{app}`.
///
/// The app keeps the user's data (`models\`, `voices\`, `NovelViewer\`,
/// `novel_metadata.db`) in that same directory, so a wrong entry here loses
/// it.
void main() {
  late List<String> lines;

  /// The entries of [section], without comments and blank lines.
  List<String> entries(String section) => lines
      .skipWhile((l) => l != '[$section]')
      .skip(1)
      .takeWhile((l) => !l.startsWith('['))
      .where((l) => l.isNotEmpty && !l.startsWith(';'))
      .toList();

  setUpAll(() {
    lines = File(
      'installer/novel_viewer.iss',
    ).readAsLinesSync().map((l) => l.trim()).toList();
  });

  test('an update removes the retired engines\' files and nothing else', () {
    expect(entries('InstallDelete'), [
      r'Type: files; Name: "{app}\qwen3_tts_ffi.dll"',
      r'Type: files; Name: "{app}\audiocpp_ffi.dll"',
      r'Type: filesandordirs; Name: "{app}\model_specs"',
    ]);
  });

  test('uninstalling removes no more than what was installed', () {
    expect(entries('UninstallDelete'), isEmpty);
  });

  test('the retired model specs are not packaged', () {
    expect(entries('Files'), isNotEmpty);
    expect(entries('Files').where((l) => l.contains('model_specs')), isEmpty);
  });
}
