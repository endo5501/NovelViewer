import 'package:flutter_test/flutter_test.dart';

import 'ios_runner_build_settings.dart';

/// The helper other platform tests resolve Info.plist with. It has to read the
/// configurations the Runner target owns, through the target's configuration
/// list, and nothing else: a block that only looks like the Runner's would
/// otherwise let a guard pass on settings Xcode never applies to the app.
void main() {
  String config(String id, String name, String settings) =>
      '''
		$id /* $name */ = {
			isa = XCBuildConfiguration;
			buildSettings = {
$settings
			};
			name = $name;
		};''';

  String project({
    required List<String> configs,
    required List<String> runnerConfigIds,
    List<String> otherTargetConfigIds = const [],
  }) =>
      '''
/* Begin PBXNativeTarget section */
		97C146ED1CF9000F007C117D /* Runner */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 97C147051CF9000F007C117D /* Build configuration list for PBXNativeTarget "Runner" */;
			name = Runner;
		};
		331C8080294A63A400263BE5 /* RunnerTests */ = {
			isa = PBXNativeTarget;
			buildConfigurationList = 331C8087294A63A400263BE5 /* Build configuration list for PBXNativeTarget "RunnerTests" */;
			name = RunnerTests;
		};
/* End PBXNativeTarget section */
/* Begin XCBuildConfiguration section */
${configs.join('\n')}
/* End XCBuildConfiguration section */
/* Begin XCConfigurationList section */
		97C147051CF9000F007C117D /* Build configuration list for PBXNativeTarget "Runner" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
${runnerConfigIds.map((id) => '\t\t\t\t$id /* x */,').join('\n')}
			);
		};
		331C8087294A63A400263BE5 /* Build configuration list for PBXNativeTarget "RunnerTests" */ = {
			isa = XCConfigurationList;
			buildConfigurations = (
${otherTargetConfigIds.map((id) => '\t\t\t\t$id /* x */,').join('\n')}
			);
		};
/* End XCConfigurationList section */
''';

  test('reads only the configurations in the Runner target\'s list', () {
    final pbxproj = project(
      configs: [
        config(
          'AAAA',
          'Debug',
          '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = a.runner;',
        ),
        // Same plist, but owned by another target.
        config(
          'BBBB',
          'Profile',
          '\t\t\t\tINFOPLIST_FILE = Runner/Info.plist;\n'
              '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = b.other;',
        ),
      ],
      runnerConfigIds: ['AAAA'],
      otherTargetConfigIds: ['BBBB'],
    );

    expect(runnerBuildSettings(pbxproj), {
      'Debug': {'PRODUCT_BUNDLE_IDENTIFIER': 'a.runner'},
    });
  });

  test('unquotes values', () {
    final pbxproj = project(
      configs: [
        config('AAAA', 'Debug', '\t\t\t\tAPP_DISPLAY_NAME = "NV Measure";'),
      ],
      runnerConfigIds: ['AAAA'],
    );

    expect(runnerBuildSettings(pbxproj)['Debug'], {
      'APP_DISPLAY_NAME': 'NV Measure',
    });
  });

  test('rejects two Runner configurations with the same name', () {
    final pbxproj = project(
      configs: [
        config('AAAA', 'Debug', '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = first;'),
        config('CCCC', 'Debug', '\t\t\t\tPRODUCT_BUNDLE_IDENTIFIER = second;'),
      ],
      runnerConfigIds: ['AAAA', 'CCCC'],
    );

    expect(() => runnerBuildSettings(pbxproj), throwsStateError);
  });

  test('rejects a listed configuration that has no block', () {
    final pbxproj = project(configs: const [], runnerConfigIds: ['DDDD']);

    expect(() => runnerBuildSettings(pbxproj), throwsStateError);
  });
}
