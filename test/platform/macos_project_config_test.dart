import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

/// Drift guard for the macOS dependency integration.
///
/// Every plugin resolves as a Swift Package on macOS, so the CocoaPods
/// integration was removed. A stray `pod install` (or an old checkout's
/// Podfile coming back through a merge) would quietly reintroduce it, and the
/// build would still succeed, so nothing else would notice.
///
/// The Podfile's `post_install` hook was also what first added the
/// "Embed Native Libraries" phase. That phase now lives in the Xcode project
/// on its own; these tests make sure dropping CocoaPods did not take it along.
void main() {
  late String pbxproj;

  String read(String path) {
    final file = File(path);
    expect(file.existsSync(), isTrue, reason: '$path must exist');
    return file.readAsStringSync();
  }

  setUpAll(() {
    pbxproj = read('macos/Runner.xcodeproj/project.pbxproj');
  });

  /// The body of the Runner app target. Checking the whole project file is
  /// not enough: a reference that moved to RunnerTests, or a definition left
  /// behind after the target stopped using it, would still match.
  String runnerTarget() {
    final match = RegExp(
      r'/\* Runner \*/ = \{\s*isa = PBXNativeTarget;(.*?)\n\t\t\};',
      dotAll: true,
    ).firstMatch(pbxproj);
    expect(match, isNotNull, reason: 'the Runner target must exist');
    return match!.group(1)!;
  }

  /// The entries of the Runner target's buildPhases list.
  String runnerBuildPhases() {
    final match = RegExp(
      r'buildPhases = \((.*?)\);',
      dotAll: true,
    ).firstMatch(runnerTarget());
    expect(match, isNotNull, reason: 'Runner must list its build phases');
    return match!.group(1)!;
  }

  group('Swift Package Manager is the only integration', () {
    test('no Podfile remains', () {
      expect(
        File('macos/Podfile').existsSync(),
        isFalse,
        reason:
            'every macOS plugin resolves as a Swift Package; a Podfile here '
            'makes flutter run pod install on every build',
      );
      expect(File('macos/Podfile.lock').existsSync(), isFalse);
    });

    test('xcconfigs no longer include the Pods xcconfig', () {
      for (final path in [
        'macos/Flutter/Flutter-Debug.xcconfig',
        'macos/Flutter/Flutter-Release.xcconfig',
      ]) {
        expect(
          read(path),
          isNot(contains('Pods/Target Support Files')),
          reason: path,
        );
      }
    });

    test('the workspace does not reference Pods.xcodeproj', () {
      final workspace = read(
        'macos/Runner.xcworkspace/contents.xcworkspacedata',
      );
      expect(workspace, isNot(contains('Pods.xcodeproj')));
    });

    test('the Xcode project carries no CocoaPods residue', () {
      // Pods_Runner also covers Pods_RunnerTests.
      expect(pbxproj, isNot(contains('Pods_Runner')));
      expect(pbxproj, isNot(contains('Pods-Runner')));
      expect(pbxproj, isNot(contains('PODS_ROOT')));
      expect(pbxproj, isNot(contains('[CP]')));
    });

    test('Runner still links the generated Swift Package', () {
      expect(
        runnerTarget(),
        contains('/* FlutterGeneratedPluginSwiftPackage */'),
        reason: 'Runner must depend on the package product',
      );

      final frameworksId = RegExp(
        r'([0-9A-F]{24}) /\* Frameworks \*/',
      ).firstMatch(runnerBuildPhases())?.group(1);
      expect(frameworksId, isNotNull, reason: 'Runner has a Frameworks phase');
      final frameworks = RegExp(
        '$frameworksId /\\* Frameworks \\*/ = \\{(.*?)\\n\\t\\t\\};',
        dotAll: true,
      ).firstMatch(pbxproj);
      expect(frameworks, isNotNull);
      expect(
        frameworks!.group(1),
        contains('/* FlutterGeneratedPluginSwiftPackage in Frameworks */'),
        reason: 'the plugins are linked through this phase',
      );
    });
  });

  group('native-library embedding survives without CocoaPods', () {
    test('the Embed Native Libraries phase still copies the dylibs', () {
      final phase = RegExp(
        r'/\* Embed Native Libraries \*/ = \{(.*?)\n\t\t\};',
        dotAll: true,
      ).firstMatch(pbxproj);
      expect(phase, isNotNull, reason: 'the embed phase must exist');
      expect(phase!.group(1), contains(r'\"${SRCROOT}\"/Frameworks/*.dylib'));
    });

    test('the Embed Native Libraries phase runs in the Runner target', () {
      expect(runnerBuildPhases(), contains('/* Embed Native Libraries */'));
    });

    group('running the phase', () {
      late Directory tempDir;
      late Directory sources;
      late Directory embedded;

      setUp(() {
        tempDir = Directory.systemTemp.createTempSync('embed_phase');
        sources = Directory(p.join(tempDir.path, 'macos', 'Frameworks'))
          ..createSync(recursive: true);
        embedded = Directory(p.join(tempDir.path, 'My App.app', 'Frameworks'))
          ..createSync(recursive: true);
      });
      tearDown(() => tempDir.deleteSync(recursive: true));

      void put(Directory dir, String name, [String content = '']) =>
          File(p.join(dir.path, name)).writeAsStringSync(content);

      /// Runs the phase's own script, as Xcode does, with a codesign that does
      /// nothing, and answers the names in the app's Frameworks afterwards.
      List<String> embed() {
        final escaped = RegExp(
          r'/\* Embed Native Libraries \*/ = \{.*?shellScript = "((?:\\.|[^"\\])*)";',
          dotAll: true,
        ).firstMatch(pbxproj)!.group(1)!;
        final script = escaped.replaceAllMapped(
          RegExp(r'\\(.)'),
          (m) => m[1] == 'n' ? '\n' : m[1]!,
        );
        final bin = Directory(p.join(tempDir.path, 'bin'))..createSync();
        final codesign = File(p.join(bin.path, 'codesign'))
          ..writeAsStringSync('#!/bin/sh\nexit 0\n');
        Process.runSync('chmod', ['+x', codesign.path]);

        final result = Process.runSync(
          '/bin/sh',
          ['-c', script],
          environment: {
            'PATH': '${bin.path}:/usr/bin:/bin',
            'SRCROOT': p.join(tempDir.path, 'macos'),
            'BUILT_PRODUCTS_DIR': tempDir.path,
            'FRAMEWORKS_FOLDER_PATH': 'My App.app/Frameworks',
            'EXPANDED_CODE_SIGN_IDENTITY': '-',
          },
        );
        expect(result.exitCode, 0, reason: '${result.stderr}');
        return [for (final e in embedded.listSync()) p.basename(e.path)]
          ..sort();
      }

      test('copies the dylibs over the ones of an earlier build', () {
        put(sources, 'libkept.dylib', 'new');
        put(embedded, 'libkept.dylib', 'old');

        expect(embed(), ['libkept.dylib']);
        expect(
          File(p.join(embedded.path, 'libkept.dylib')).readAsStringSync(),
          'new',
        );
      });

      test('removes a dylib an earlier build embedded and that is gone', () {
        put(sources, 'libkept.dylib');
        put(embedded, 'libkept.dylib');
        put(embedded, 'libretired.dylib');
        // Xcode and Flutter place frameworks in the same directory.
        Directory(p.join(embedded.path, 'App.framework')).createSync();

        expect(embed(), ['App.framework', 'libkept.dylib']);
      });

      test('succeeds with no dylib built', () {
        expect(embed(), isEmpty);
      });
    }, skip: Platform.isWindows ? 'The phase is a /bin/sh script' : false);
  });
}
