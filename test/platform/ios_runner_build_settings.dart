/// Reads the Runner target's build settings out of the iOS project file, per
/// build configuration, so tests can resolve the `$(NAME)` references in
/// `ios/Runner/Info.plist` the way Xcode does for each configuration.
///
/// The Runner's configurations are the `XCBuildConfiguration` blocks whose
/// settings point at `Runner/Info.plist`; RunnerTests and the project-level
/// configurations do not. Only plain `KEY = value;` lines are read, which is
/// all the settings the tests look at use.
Map<String, Map<String, String>> runnerBuildSettings(String pbxproj) {
  final configs = <String, Map<String, String>>{};
  final blocks = RegExp(
    r'isa = XCBuildConfiguration;.*?buildSettings = \{(.*?)\n\t\t\t\};\s*name = (\w+);',
    dotAll: true,
  ).allMatches(pbxproj);
  for (final block in blocks) {
    final body = block.group(1)!;
    if (!body.contains('INFOPLIST_FILE = Runner/Info.plist;')) continue;
    final settings = <String, String>{};
    for (final line in RegExp(
      r'^\t\t\t\t(\w+) = ([^;\n]*);$',
      multiLine: true,
    ).allMatches(body)) {
      var value = line.group(2)!;
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1);
      }
      settings[line.group(1)!] = value;
    }
    configs[block.group(2)!] = settings;
  }
  return configs;
}

/// Replaces each `$(NAME)` in [text] with [settings]' value for NAME, leaving
/// references it has no value for as they are.
String resolveBuildSettings(String text, Map<String, String> settings) =>
    text.replaceAllMapped(
      RegExp(r'\$\((\w+)\)'),
      (m) => settings[m.group(1)!] ?? m.group(0)!,
    );
