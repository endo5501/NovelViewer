// Host-side driver for integration tests run with `flutter drive`.
//
// Physical iOS devices need `flutter drive --profile`: `flutter test` always
// launches a JIT debug build, which iPadOS 26 refuses to execute without a
// debugger attached (EXC_BAD_ACCESS, KERN_CODESIGN_ERROR at startup).
//
// Debug and profile builds install as the measurement app
// (com.endo5501.novelViewer.measure, shown as "NV Measure"), not as the
// reader's app, which only release builds carry. A debug or profile
// `flutter drive` run ends by uninstalling the app it installed, so it removes
// the measurement app and its data, never the reader's novels or settings
// (openspec change
// ios-measurement-separate-app). On a device, run measurements through
// scripts/measure_ios.sh: it clears what an interrupted drive leaves behind,
// which would otherwise make the next run launch a stale build, and passes
// --keep-app-running to keep the measurement app and its downloaded models
// for the next run. Never drive a device with --release: that build is the
// reader's app, and the run would remove it. Remove the measurement app
// with `xcrun devicectl device uninstall app` when its storage is wanted back
// (docs/ios.md). The simulator keeps no measurement-app data between runs
// unless --keep-app-running is given there too.
//
// The test's reportData lands in build/integration_response_data.json on the
// host, including when the test fails, so a partial measurement is not lost.

import 'package:integration_test/integration_test_driver.dart';

Future<void> main() => integrationDriver(
  // A first run downloads the Piper model and dictionary before measuring,
  // which can outlast the 20-minute default on a slow connection.
  timeout: const Duration(minutes: 30),
  writeResponseOnFailure: true,
);
