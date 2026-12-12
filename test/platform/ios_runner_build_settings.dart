/// Reads the Runner target's build settings out of the iOS project file, per
/// build configuration, so tests can resolve the `$(NAME)` references in
/// `ios/Runner/Info.plist` the way Xcode does for each configuration.
///
/// The configurations are found the way Xcode finds them: from the Runner
/// native target to its `buildConfigurationList`, and from that list to each
/// `XCBuildConfiguration` by ID. A block that merely looks like the Runner's,
/// such as another target's configuration pointing at the same plist, is not
/// read. Only plain `KEY = value;` lines are read, which is all the settings
/// the tests look at use.
///
/// Throws a [StateError] when the Runner target, its list or a listed
/// configuration is missing, or when two of its configurations share a name.
Map<String, Map<String, String>> runnerBuildSettings(String pbxproj) {
  final target = RegExp(
    r'\t\t\w+ /\* Runner \*/ = \{\s*isa = PBXNativeTarget;(.*?)\n\t\t\};',
    dotAll: true,
  ).firstMatch(pbxproj);
  final listId = target == null
      ? null
      : RegExp(
          r'buildConfigurationList = (\w+) ',
        ).firstMatch(target.group(1)!)?.group(1);
  if (listId == null) {
    throw StateError('no Runner native target with a configuration list');
  }

  final list = RegExp(
    '\\t\\t$listId /\\*[^*]*\\*/ = \\{\\s*isa = XCConfigurationList;(.*?)\\n\\t\\t\\};',
    dotAll: true,
  ).firstMatch(pbxproj);
  if (list == null) throw StateError('configuration list $listId not found');
  final configIds = RegExp(
    r'buildConfigurations = \((.*?)\);',
    dotAll: true,
  ).firstMatch(list.group(1)!);
  if (configIds == null) {
    throw StateError('configuration list $listId has no configurations');
  }

  final configs = <String, Map<String, String>>{};
  for (final id in RegExp(
    r'^\s*(\w+) /\*',
    multiLine: true,
  ).allMatches(configIds.group(1)!).map((m) => m.group(1)!)) {
    final block = RegExp(
      '\\t\\t$id /\\*[^*]*\\*/ = \\{\\s*isa = XCBuildConfiguration;'
      r'.*?buildSettings = \{(.*?)\n\t\t\t\};\s*name = (\w+);',
      dotAll: true,
    ).firstMatch(pbxproj);
    if (block == null) throw StateError('configuration $id not found');
    final name = block.group(2)!;
    if (configs.containsKey(name)) {
      throw StateError('Runner has two configurations named $name');
    }
    final settings = <String, String>{};
    for (final line in RegExp(
      r'^\t\t\t\t(\w+) = ([^;\n]*);$',
      multiLine: true,
    ).allMatches(block.group(1)!)) {
      var value = line.group(2)!;
      if (value.length >= 2 && value.startsWith('"') && value.endsWith('"')) {
        value = value.substring(1, value.length - 1);
      }
      settings[line.group(1)!] = value;
    }
    configs[name] = settings;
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
