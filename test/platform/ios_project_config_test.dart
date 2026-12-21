import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'ios_runner_build_settings.dart';

/// Drift guard for the iOS build configuration.
///
/// Almost everything that makes the app run on an iPad and an iPhone lives in Xcode
/// configuration rather than Dart, so it is invisible to the rest of the suite
/// and easy to lose: `flutter build ios` rewrites parts of the project on its
/// own, Xcode rewrites others whenever the project is opened, and a stray
/// `pod install` can reintroduce the CocoaPods integration that was
/// deliberately removed. None of that breaks a desktop build, so nothing else
/// would notice.
///
/// These assertions do not prove the app builds. They prove the decisions
/// recorded in the change are still in the files.
///
/// Modelled on `test/installer/windows_installer_files_test.dart`, which
/// guards the Inno Setup whitelist the same way.
void main() {
  late String infoPlist;
  late String pbxproj;
  late String debugXcconfig;
  late String releaseXcconfig;

  String read(String path) {
    final file = File(path);
    expect(file.existsSync(), isTrue, reason: '$path must exist');
    // A Windows checkout (core.autocrlf=true, as on the CI runner) has CRLF
    // endings; the expectations below are written with LF.
    return file.readAsStringSync().replaceAll('\r\n', '\n');
  }

  /// Runs `git` with [args], or returns null when git is unavailable — a
  /// checkout without `.git`, or an image with no git installed. A missing git
  /// must not masquerade as a misconfigured project.
  ProcessResult? git(List<String> args) {
    try {
      return Process.runSync('git', args);
    } on ProcessException {
      return null;
    }
  }

  setUpAll(() {
    infoPlist = read('ios/Runner/Info.plist');
    pbxproj = read('ios/Runner.xcodeproj/project.pbxproj');
    debugXcconfig = read('ios/Flutter/Debug.xcconfig');
    releaseXcconfig = read('ios/Flutter/Release.xcconfig');
  });

  /// Returns the tag name of the value element that follows [key] in a plist,
  /// e.g. `true`, `false`, `string`, `dict`. Null when the key is absent.
  String? plistValueTag(String plist, String key) {
    final match = RegExp(
      '<key>${RegExp.escape(key)}</key>\\s*<([a-zA-Z]+)\\s*/?>',
    ).firstMatch(plist);
    return match?.group(1);
  }

  group('measurement app', () {
    // `flutter drive` uninstalls the app it installed when a run ends. Debug
    // and profile builds therefore carry a bundle ID of their own, so an
    // on-device measurement removes the measurement app and never the reader's
    // app and its novels (openspec change ios-measurement-separate-app).
    const readerId = 'com.endo5501.novelViewer';
    const measureId = 'com.endo5501.novelViewer.measure';

    test(
      'Runner has exactly the Debug, Profile and Release configurations',
      () {
        expect(runnerBuildSettings(pbxproj).keys.toSet(), {
          'Debug',
          'Profile',
          'Release',
        });
      },
    );

    test('Release keeps the reader\'s bundle ID and name', () {
      final release = runnerBuildSettings(pbxproj)['Release']!;
      expect(release['PRODUCT_BUNDLE_IDENTIFIER'], readerId);
      expect(
        resolveBuildSettings(infoPlist, release),
        contains(
          '<key>CFBundleDisplayName</key>\n\t<string>Novel Viewer</string>',
        ),
      );
    });

    test('debug and profile builds are the measurement app', () {
      for (final configuration in ['Debug', 'Profile']) {
        final settings = runnerBuildSettings(pbxproj)[configuration]!;
        expect(
          settings['PRODUCT_BUNDLE_IDENTIFIER'],
          measureId,
          reason: configuration,
        );
        expect(
          resolveBuildSettings(infoPlist, settings),
          contains(
            '<key>CFBundleDisplayName</key>\n\t<string>NV Measure</string>',
          ),
          reason: configuration,
        );
      }
    });

    test('Info.plist takes the bundle ID from the build configuration', () {
      expect(
        infoPlist,
        contains(
          '<key>CFBundleIdentifier</key>\n\t<string>\$(PRODUCT_BUNDLE_IDENTIFIER)</string>',
        ),
      );
    });
  });

  group('Files app exposure', () {
    // Without these two keys the library is sealed inside the sandbox: the
    // reader cannot add a text file by hand or copy one out, which is the only
    // way in on a build that has no sync mechanism.
    test('Info.plist enables file sharing', () {
      expect(
        plistValueTag(infoPlist, 'UIFileSharingEnabled'),
        'true',
        reason: 'UIFileSharingEnabled must be present and true',
      );
    });

    // Without `audio`, iOS suspends the app as soon as the screen locks and
    // read-aloud playback stops. Any other mode would claim something the app
    // does not do.
    test('Info.plist declares audio as its only background mode', () {
      final block = RegExp(
        r'<key>UIBackgroundModes</key>\s*<array>(.*?)</array>',
        dotAll: true,
      ).firstMatch(infoPlist);
      expect(block, isNotNull, reason: 'UIBackgroundModes must be declared');
      final modes = RegExp(
        r'<string>([^<]*)</string>',
      ).allMatches(block!.group(1)!).map((m) => m.group(1)).toList();
      expect(modes, ['audio']);
    });

    test('Info.plist supports opening documents in place', () {
      expect(
        plistValueTag(infoPlist, 'LSSupportsOpeningDocumentsInPlace'),
        'true',
        reason: 'LSSupportsOpeningDocumentsInPlace must be present and true',
      );
    });
  });

  group('local network access', () {
    // Reaching an LLM server the reader runs on their own machine means
    // reaching a host on the local network, which iOS gates behind the
    // reader's permission. Without a purpose string the system has nothing to
    // show in the prompt and the connection is refused, which surfaces as a
    // connection error the reader cannot act on: the settings section is
    // visible, the address is right, and the analysis fails every time.
    test('Info.plist declares a local network usage description', () {
      expect(
        plistValueTag(infoPlist, 'NSLocalNetworkUsageDescription'),
        'string',
        reason: 'NSLocalNetworkUsageDescription must be present as a string',
      );
    });

    test('no transport-policy exception is declared', () {
      // The requests are sent through `dart:io`'s `HttpClient`, which opens its
      // own sockets rather than going through the URL loading system App
      // Transport Security is enforced in, so an exception here would buy
      // nothing and would only invite someone to widen it later.
      expect(
        infoPlist.contains('NSAppTransportSecurity'),
        isFalse,
        reason: 'the HTTP client in use is not subject to that policy',
      );
    });

    test('the usage description says what the connection is for', () {
      final match = RegExp(
        '<key>NSLocalNetworkUsageDescription</key>\\s*<string>(.*?)</string>',
        dotAll: true,
      ).firstMatch(infoPlist);

      expect(match, isNotNull);
      expect(
        match!.group(1)!.trim(),
        isNotEmpty,
        reason: 'an empty purpose string tells the reader nothing',
      );
    });
  });

  group('device family', () {
    test('every build configuration targets iPhone and iPad', () {
      final assignments = RegExp(
        r'TARGETED_DEVICE_FAMILY = "?([0-9,]+)"?;',
      ).allMatches(pbxproj).map((m) => m.group(1)).toList();

      expect(
        assignments,
        isNotEmpty,
        reason: 'TARGETED_DEVICE_FAMILY must be set explicitly',
      );
      expect(
        assignments,
        everyElement('1,2'),
        reason: 'one configuration left at "2" would ship an iPad-only build',
      );
    });

    test('iPhone runs in portrait only', () {
      // The key without a suffix is the list iOS applies to an iPhone. A
      // landscape phone is wide enough for the wide layout but too short for
      // it, and the reader holds the phone upright.
      final match = RegExp(
        r'<key>UISupportedInterfaceOrientations</key>\s*<array>(.*?)</array>',
        dotAll: true,
      ).firstMatch(infoPlist);

      expect(
        match,
        isNotNull,
        reason: 'the iPhone orientation list must exist',
      );
      final orientations = RegExp(
        r'<string>(.*?)</string>',
      ).allMatches(match!.group(1)!).map((m) => m.group(1)).toList();
      expect(orientations, ['UIInterfaceOrientationPortrait']);
    });

    test('iPad orientations stay unrestricted', () {
      final match = RegExp(
        r'<key>UISupportedInterfaceOrientations~ipad</key>\s*<array>(.*?)</array>',
        dotAll: true,
      ).firstMatch(infoPlist);

      expect(match, isNotNull, reason: 'the ~ipad orientation list must exist');
      final body = match!.group(1)!;
      for (final orientation in const [
        'UIInterfaceOrientationPortrait',
        'UIInterfaceOrientationPortraitUpsideDown',
        'UIInterfaceOrientationLandscapeLeft',
        'UIInterfaceOrientationLandscapeRight',
      ]) {
        expect(
          body,
          contains(orientation),
          reason: 'portrait reading must stay supported alongside landscape',
        );
      }
    });
  });

  group('native frameworks', () {
    /// Parses "16.3" into comparable integer parts, missing parts as zero.
    List<int> version(String v) {
      final parts = v.trim().split('.').map(int.parse).toList();
      while (parts.length < 3) {
        parts.add(0);
      }
      return parts;
    }

    bool atLeast(String actual, String floor) {
      final a = version(actual), f = version(floor);
      for (var i = 0; i < 3; i++) {
        if (a[i] != f[i]) return a[i] > f[i];
      }
      return true;
    }

    test('the app deployment target is not below any embedded framework', () {
      // The embed phase ships every xcframework in ios/Frameworks with every
      // build. An embedded framework requiring a newer OS than the app declares
      // fails App Store validation, and on the older OS the framework cannot
      // load at all. The xcframeworks are built locally and not tracked, so
      // this only has something to compare once they have been built.
      final frameworkPlists = Directory('ios/Frameworks').existsSync()
          ? Directory('ios/Frameworks')
                .listSync(recursive: true)
                .whereType<File>()
                .where(
                  (f) =>
                      f.path.endsWith('.framework/Info.plist') &&
                      f.path.contains('.xcframework/'),
                )
                .toList()
          : <File>[];
      final floors = [
        for (final plist in frameworkPlists)
          RegExp(
            r'<key>MinimumOSVersion</key>\s*<string>([0-9.]+)</string>',
          ).firstMatch(plist.readAsStringSync())!.group(1)!,
      ];

      final targets = RegExp(
        r'IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);',
      ).allMatches(pbxproj).map((m) => m.group(1)!).toList();
      expect(targets, isNotEmpty);

      for (final floor in floors) {
        for (final target in targets) {
          expect(
            atLeast(target, floor),
            isTrue,
            reason:
                'IPHONEOS_DEPLOYMENT_TARGET $target is below an embedded '
                'framework that requires $floor',
          );
        }
      }
    });

    test('the embed phase reads ios/Frameworks and keeps no name list', () {
      final phase = RegExp(
        r'/\* Embed Native Frameworks \*/ = \{(.*?)\n\t\t\};',
        dotAll: true,
      ).firstMatch(pbxproj);
      expect(phase, isNotNull, reason: 'the embed phase must exist');
      final body = phase!.group(1)!;

      expect(body, contains('alwaysOutOfDate = 1;'));
      expect(body, contains(RegExp(r'inputPaths = \(\s*\);')));
      expect(body, contains(RegExp(r'outputPaths = \(\s*\);')));
      expect(body, contains(r'/Frameworks/*.xcframework'));
      expect(
        body.contains('piper_plus'),
        isFalse,
        reason: 'the directory is the only list of what ships',
      );
    });

    test('the embed phase removes frameworks it embedded before', () {
      // An incremental build reuses the app bundle, and the phase declares no
      // outputs Xcode could clean: without this, removing an xcframework left
      // its old signed binary in the app (spec ios-build-target).
      final phase = RegExp(
        r'/\* Embed Native Frameworks \*/ = \{(.*?)\n\t\t\};',
        dotAll: true,
      ).firstMatch(pbxproj);
      expect(phase, isNotNull);
      final body = phase!.group(1)!;

      // What it embedded is recorded outside the app bundle...
      expect(body, contains(r'${TARGET_TEMP_DIR}'));
      expect(body, contains('embedded_native_frameworks.txt'));
      // ...and read back to remove what is no longer embedded.
      expect(
        RegExp(r'while (IFS= )?read').hasMatch(body),
        isTrue,
        reason: 'the previous list must be read back',
      );

      // A framework is recorded before it is copied, so one copied by a run
      // that fails later (signing, another framework) is still known.
      final recordedAt = body.indexOf(r'>> \"$MANIFEST\"');
      final copiedAt = body.indexOf('cp -R');
      expect(recordedAt, isNonNegative, reason: 'ownership must be recorded');
      expect(recordedAt, lessThan(copiedAt));
    });

    test('the embed phase runs in the Runner target', () {
      final runner = RegExp(
        r'/\* Runner \*/ = \{\s*isa = PBXNativeTarget;.*?buildPhases = \((.*?)\);',
        dotAll: true,
      ).firstMatch(pbxproj);
      expect(runner, isNotNull);
      expect(runner!.group(1), contains('/* Embed Native Frameworks */'));
    });
  });

  group('Swift Package Manager is the only integration', () {
    test('no Podfile remains', () {
      expect(
        File('ios/Podfile').existsSync(),
        isFalse,
        reason:
            'every iOS plugin resolves as a Swift Package; a Podfile here '
            'only costs build time',
      );
      expect(File('ios/Podfile.lock').existsSync(), isFalse);
    });

    test('xcconfigs no longer include the Pods xcconfig', () {
      expect(debugXcconfig, isNot(contains('Pods/Target Support Files')));
      expect(releaseXcconfig, isNot(contains('Pods/Target Support Files')));
    });

    test('the workspace does not reference Pods.xcodeproj', () {
      final workspace = read('ios/Runner.xcworkspace/contents.xcworkspacedata');
      expect(workspace, isNot(contains('Pods.xcodeproj')));
    });

    // Xcode keeps a copy of the resolution in each container, and writes none
    // while every package is local, as when no plugin pulls in a remote Swift
    // package. Once it writes them, both belong in the tree and must agree.
    final pins = [
      File(
        'ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved',
      ),
      File('ios/Runner.xcworkspace/xcshareddata/swiftpm/Package.resolved'),
    ].where((file) => file.existsSync()).toList();

    test('the Swift Package pins are tracked', () {
      for (final file in pins) {
        final tracked = git(['ls-files', '--error-unmatch', file.path]);
        if (tracked == null) continue;
        expect(
          tracked.exitCode,
          0,
          reason: '${file.path} must be committed, not ignored',
        );
      }
    });

    test('the two pin files agree', () {
      expect(
        pins,
        anyOf(isEmpty, hasLength(2)),
        reason: 'a pin file in one container only',
      );
      if (pins.isEmpty) return;
      expect(
        pins[1].readAsStringSync(),
        pins[0].readAsStringSync(),
        reason:
            'a resolution updated through one container but not the other '
            'would pin different plugin versions depending on how the '
            'project is opened',
      );
    });
  });

  group('signing identity stays out of the repository', () {
    test('xcconfigs optionally include the local override', () {
      // `#include?` rather than `#include`: a fresh clone has no
      // Local.xcconfig and must still configure.
      expect(debugXcconfig, contains('#include? "Local.xcconfig"'));
      expect(releaseXcconfig, contains('#include? "Local.xcconfig"'));
    });

    test('the local override is ignored by git', () {
      final ignored = git(['check-ignore', '-q', 'ios/Flutter/Local.xcconfig']);
      if (ignored == null) {
        markTestSkipped('git is not available');
        return;
      }
      expect(
        ignored.exitCode,
        0,
        reason:
            'a committed DEVELOPMENT_TEAM would collide with every other '
            'developer and land in the public history',
      );
    });

    test('no team identifier is committed', () {
      final assignments = RegExp(
        r'DEVELOPMENT_TEAM = ([^;]*);',
      ).allMatches(pbxproj).map((m) => m.group(1)!.trim()).toList();

      expect(
        assignments.where((v) => v.isNotEmpty && v != '""'),
        isEmpty,
        reason: 'DEVELOPMENT_TEAM belongs in the untracked Local.xcconfig',
      );
    });
  });

  group("Flutter's required migrations are committed", () {
    // A build applies these automatically. If they are not committed, every
    // build dirties the working tree.
    test('the UIScene lifecycle migration is in Info.plist', () {
      expect(plistValueTag(infoPlist, 'UIApplicationSceneManifest'), 'dict');
      expect(infoPlist, contains('FlutterSceneDelegate'));
    });

    test('the app delegate registers plugins via the implicit engine', () {
      final appDelegate = read('ios/Runner/AppDelegate.swift');
      expect(appDelegate, contains('FlutterImplicitEngineDelegate'));
      expect(appDelegate, contains('didInitializeImplicitFlutterEngine'));
    });
  });
}
