## ADDED Requirements

### Requirement: Debug and profile builds install as a separate measurement app
The Runner target's Release configuration SHALL keep the bundle ID `com.endo5501.novelViewer`. Its Debug and Profile configurations SHALL use `com.endo5501.novelViewer.measure`. On-device measurement runs as a profile build through `flutter drive`, which uninstalls the app it installed when the run ends. With a bundle ID of its own, such a run installs and removes only the measurement app, and never touches the reader's app or its data, even when the command carries no extra flag.

#### Scenario: Release keeps the reader's bundle ID
- **WHEN** the Runner target's build settings are resolved for the Release configuration
- **THEN** `PRODUCT_BUNDLE_IDENTIFIER` is `com.endo5501.novelViewer`

#### Scenario: Debug and Profile use the measurement bundle ID
- **WHEN** the Runner target's build settings are resolved for the Debug and for the Profile configuration
- **THEN** `PRODUCT_BUNDLE_IDENTIFIER` is `com.endo5501.novelViewer.measure` in both

#### Scenario: A measurement run leaves the reader's app and data in place
- **GIVEN** the reader's app (release build) is installed and holds a novel
- **WHEN** an integration test is run on the same device or simulator with `flutter drive`, with or without `--keep-app-running`
- **THEN** afterwards the reader's app is still installed, its data container is the same one, and the novel is still in it

### Requirement: The measurement app is distinguishable on the device
The measurement app SHALL show a display name different from the reader's app (`Novel Viewer`), so the two can be told apart on the home screen and in the Files app, whose folder for an app's documents carries the app's name. The Release configuration SHALL keep `Novel Viewer`.

#### Scenario: Display names differ by configuration
- **WHEN** the built app's `Info.plist` is inspected for a Release build and for a Profile build
- **THEN** `CFBundleDisplayName` is `Novel Viewer` in the Release build and a different, non-empty name in the Profile build

### Requirement: The measurement app is documented
The iOS documentation SHALL say that debug and profile builds, and so every debug or profile `flutter drive` and `flutter run`, install as the measurement app (`com.endo5501.novelViewer.measure`), so such a run needs no backup of the reader's data. It SHALL say that a device run is given `--keep-app-running` to keep the app and its models between runs, give the command that removes the app, and say that reading-progress sync is unavailable in it.

#### Scenario: The measurement app is documented as separate
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it states that debug and profile builds install as the measurement app with its own bundle ID, that a debug or profile measurement run leaves the reader's app and data untouched, how to remove the measurement app, and that reading-progress sync is unavailable in it

### Requirement: A release drive on a device is warned against
A release build carries the reader's bundle ID, so `flutter drive --release` on a device installs over the reader's app and removes it, with its data, when the run ends. The iOS documentation SHALL warn against running `flutter drive` or `flutter run` with `--release` on a device, and SHALL say that device measurements run as profile builds.

#### Scenario: The release-drive warning is discoverable
- **WHEN** a developer reads the iOS documentation on the measurement app
- **THEN** it warns that a `--release` drive on a device replaces and then removes the reader's app, and says to measure with profile builds

### Requirement: Device measurements start from a clean build state
`scripts/measure_ios.sh` SHALL be the entry point for on-device measurement. Before each run it SHALL remove the `CONFIGURATION_BUILD_DIR` line an interrupted `flutter drive` leaves in `ios/Flutter/Generated.xcconfig`, and `build/ios/iphoneos/Runner.app`, so the run cannot launch a stale build, such as a release build of the reader's app. It SHALL then run `flutter drive --profile --keep-app-running` with the given test and arguments.

#### Scenario: Leftovers of an interrupted run are cleared
- **GIVEN** `Generated.xcconfig` holds a `CONFIGURATION_BUILD_DIR` line and `build/ios/iphoneos/Runner.app` exists
- **WHEN** `scripts/measure_ios.sh` is run with a test and a device
- **THEN** the line and the app bundle are removed, the rest of `Generated.xcconfig` is kept, and `flutter drive --profile --keep-app-running` is run with the test and the remaining arguments

### Requirement: The measurement entry point runs profile builds only
`scripts/measure_ios.sh` SHALL refuse `--release`, `--debug`, `--use-application-binary` and any form of `--no-keep-app-running` or `--keep-app-running=<value>`. A release build, or a prebuilt binary that may be one, is the reader's app; a debug build cannot start on a device without a debugger; and the measurement app is kept between runs.

#### Scenario: A release or debug run is refused
- **WHEN** `scripts/measure_ios.sh` is given `--release`, `--debug`, `--use-application-binary`, `--no-keep-app-running` or `--keep-app-running=false`
- **THEN** it exits with an error without changing any file and without running `flutter drive`

### Requirement: The device install script installs only the reader's app
`scripts/install_ios.sh` SHALL install the built app only when its `CFBundleIdentifier` is `com.endo5501.novelViewer`. A debug or profile build at the same path is the measurement app, and installing it would report success while the reader's app stays as it was. Otherwise it SHALL stop with an error before backing up or installing anything.

#### Scenario: A measurement build is not installed
- **GIVEN** `build/ios/iphoneos/Runner.app` is a profile build with bundle ID `com.endo5501.novelViewer.measure`
- **WHEN** `scripts/install_ios.sh --no-build --backup` is run
- **THEN** it exits with an error naming that bundle ID, and copies nothing from and installs nothing on any device

## MODIFIED Requirements

### Requirement: iOS build prerequisites and constraints are documented
Building for iOS requires Xcode's iOS platform component in addition to the SDK; without it the build fails with `iOS ... is not installed` even though `xcodebuild -showsdks` lists the SDK. A debug build cannot be launched from the device's home screen at all, because it needs JIT, which iOS permits only under Flutter's tooling. Both constraints SHALL be documented for developers, along with how to supply the signing identity.

The Piper TTS native frameworks are built separately by `scripts/build_piper_ios.sh`, and a viewer-only build succeeds without them. The documentation SHALL state how to build those frameworks, that the iOS build patches piper-plus and when the patch is to be removed, and that the frameworks are optional for a viewer-only build. It SHALL also explain how to run the on-device synthesis test, including that on a physical device it must run as a profile build through `flutter drive`.

The speech.cpp framework is built separately by `scripts/build_speech_ios.sh`. It is what Irodori-TTS runs on in the iOS app. Like the Piper frameworks, it is optional for a viewer-only build, and a build without it reports the missing library when Irodori-TTS is first loaded. The documentation SHALL state:
- how to build the framework;
- that the framework stays in `ios/Frameworks/` for an app build that offers Irodori-TTS;
- how to run its on-device measurement test with a chosen quantization;
- where the measurements are written.

The documentation SHALL also say that installing a release build over the reader's app with `xcrun devicectl device install app` keeps its data.

#### Scenario: Platform component prerequisite is discoverable
- **WHEN** a developer reads the project's build documentation
- **THEN** it states that the Xcode iOS platform component must be installed before an iOS build can run

#### Scenario: The release-only launch constraint is discoverable
- **WHEN** a developer reads the project's build documentation
- **THEN** it states that installing on a device for ordinary use requires a release build, and that a debug build launched from the home screen only reports that it cannot start

#### Scenario: The signing setup is discoverable
- **WHEN** a developer reads the project's build documentation
- **THEN** it explains how to create the untracked `Local.xcconfig` with a development team, and that a free provisioning profile expires after seven days

#### Scenario: The native TTS framework build is discoverable
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it names `scripts/build_piper_ios.sh` as the step that produces the Piper frameworks, explains the piper-plus patch and its removal condition, and states that the iOS build succeeds without the frameworks when only the viewer is needed

#### Scenario: The on-device synthesis test procedure is discoverable
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it gives the command that runs the synthesis test on the Simulator and, through `scripts/measure_ios.sh` (a profile `flutter drive` with `--keep-app-running`), on a connected iPad, and says where the measurements are written

#### Scenario: The speech.cpp framework is documented as part of the app build
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it names `scripts/build_speech_ios.sh` as the step that produces the framework Irodori-TTS runs on, and says to keep the framework in `ios/Frameworks/` when building the app with Irodori-TTS

#### Scenario: The speech.cpp measurement procedure is discoverable
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it gives the `scripts/measure_ios.sh` command that runs the measurement test with a chosen quantization on a connected iPad, and says where the measurements are written

#### Scenario: Installing over the app keeps its data
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it states that `xcrun devicectl device install app` with a release build installs over the reader's app and keeps its data
