## Purpose

Defines the committed state of the `ios/` project so NovelViewer builds and runs on both iPad and iPhone: a device family covering both, with unrestricted orientations on iPad and portrait only on iPhone, a `Documents` library the reader can reach from the Files app, a declared local-network usage description so the reader can be asked for permission to reach a self-hosted LLM server, Swift Package Manager as the sole dependency integration (no CocoaPods on iOS; the macOS integration is specified by `macos-build-target`), a signing identity kept out of the repository behind an untracked `Local.xcconfig`, Flutter's required project migrations tracked so a build never rewrites tracked files, native frameworks under `ios/Frameworks/` embedded and signed without a static list (and without breaking a build that has none), and documented build prerequisites and constraints.

## Requirements

### Requirement: iPhone and iPad device family
The iOS build SHALL target both iPhone and iPad. `TARGETED_DEVICE_FAMILY` in `ios/Runner.xcodeproj/project.pbxproj` SHALL be `"1,2"` for every build configuration.

On iPhone the app SHALL run in portrait only. `UISupportedInterfaceOrientations` in `ios/Runner/Info.plist`, the list iOS applies to an iPhone, SHALL contain `UIInterfaceOrientationPortrait` and no other orientation. A landscape iPhone is 852pt wide but only about 393pt tall, so the width-based shell layout would put the wide layout, with its search column, into a screen too short for it; the reader uses the phone upright, so the app does not offer that layout there at all.

On iPad the orientations SHALL remain unrestricted: `UISupportedInterfaceOrientations~ipad` SHALL list portrait, portrait-upside-down, landscape-left and landscape-right, so restricting the iPhone does not change how the app behaves on an iPad.

#### Scenario: Device family is iPhone and iPad
- **WHEN** `ios/Runner.xcodeproj/project.pbxproj` is inspected
- **THEN** every `TARGETED_DEVICE_FAMILY` assignment is `"1,2"`

#### Scenario: iPhone is portrait only
- **WHEN** `ios/Runner/Info.plist` is inspected
- **THEN** `UISupportedInterfaceOrientations` lists `UIInterfaceOrientationPortrait` and no landscape or upside-down orientation

#### Scenario: Rotating an iPhone keeps the app upright
- **WHEN** the app is running on an iPhone and the phone is turned to landscape
- **THEN** the app stays in portrait

#### Scenario: iPad orientations remain unrestricted
- **WHEN** `ios/Runner/Info.plist` is inspected
- **THEN** `UISupportedInterfaceOrientations~ipad` lists portrait, portrait-upside-down, landscape-left and landscape-right

### Requirement: Library is reachable from the Files app
The iOS build SHALL expose its `Documents` directory to the Files app so the reader can inspect, add and remove novel files without the app. `ios/Runner/Info.plist` SHALL declare `UIFileSharingEnabled` and `LSSupportsOpeningDocumentsInPlace`, both true.

#### Scenario: File sharing keys are declared
- **WHEN** `ios/Runner/Info.plist` is inspected
- **THEN** `UIFileSharingEnabled` is `true` and `LSSupportsOpeningDocumentsInPlace` is `true`

#### Scenario: The library folder is what the reader sees
- **WHEN** the app has started at least once on iOS and the Files app is opened
- **THEN** a `NovelViewer` folder appears under the app's directory, holding the novel folders

### Requirement: Local network access is declared
The LLM server a reader's summaries are produced by is one they run themselves, which on a tablet means a host on the local network. iOS gates reaching such a host behind the reader's permission, and the system has nothing to put in that prompt without a purpose string. `ios/Runner/Info.plist` SHALL declare `NSLocalNetworkUsageDescription` with a non-empty string saying what the connection is for.

Without it the failure is silent and misleading: the settings section is present, the address the reader entered is correct, and every analysis fails with a connection error that names no cause. The transport policy that restricts plaintext HTTP is a separate matter and needs no key here, because the requests are sent through `dart:io`'s `HttpClient`, which opens its own sockets rather than going through the URL loading system that policy is enforced in.

#### Scenario: The usage description is declared
- **WHEN** `ios/Runner/Info.plist` is inspected
- **THEN** `NSLocalNetworkUsageDescription` is present and its value is a non-empty string

#### Scenario: No transport-policy exception is added for it
- **WHEN** `ios/Runner/Info.plist` is inspected
- **THEN** it declares no App Transport Security exception, since the HTTP client in use is not subject to that policy

### Requirement: iOS integrates dependencies through Swift Package Manager alone
Every plugin the project depends on resolves as a Swift Package for iOS, so the iOS target SHALL NOT carry a CocoaPods integration. `ios/Podfile` SHALL NOT exist, and neither `ios/Flutter/Debug.xcconfig` nor `ios/Flutter/Release.xcconfig` SHALL include a `Pods-Runner` xcconfig. The macOS target's dependency integration is specified by the `macos-build-target` capability.

#### Scenario: No Podfile on iOS
- **WHEN** the `ios/` directory is inspected
- **THEN** no `Podfile` and no `Podfile.lock` are present

#### Scenario: xcconfigs carry no Pods include
- **WHEN** `ios/Flutter/Debug.xcconfig` and `ios/Flutter/Release.xcconfig` are inspected
- **THEN** neither includes a path under `Pods/Target Support Files`

#### Scenario: Swift Package pins are tracked
- **WHEN** at least one plugin brings in a remote Swift Package and the repository is inspected
- **THEN** the `xcshareddata/swiftpm/Package.resolved` file under both `ios/Runner.xcodeproj/project.xcworkspace/` and `ios/Runner.xcworkspace/` is tracked by Git

#### Scenario: The two pin files agree
- **WHEN** `Package.resolved` exists in either container
- **THEN** it exists in both and their contents are identical, so the resolved plugin versions do not depend on which container the project is opened through

#### Scenario: No pins while every package is local
- **WHEN** no plugin brings in a remote Swift Package
- **THEN** Xcode writes no `Package.resolved`, and neither container carries one

### Requirement: Signing identity is kept out of the repository
The developer's `DEVELOPMENT_TEAM` SHALL NOT be committed. The iOS xcconfigs SHALL optionally include an untracked `ios/Flutter/Local.xcconfig` that supplies it, and the build configuration SHALL remain valid when that file is absent.

#### Scenario: xcconfigs include the local override
- **WHEN** `ios/Flutter/Debug.xcconfig` and `ios/Flutter/Release.xcconfig` are inspected
- **THEN** each contains an optional include of `Local.xcconfig`

#### Scenario: The local override is ignored by Git
- **WHEN** `.gitignore` rules are evaluated against `ios/Flutter/Local.xcconfig`
- **THEN** the path is ignored

#### Scenario: No team identifier in the project file
- **WHEN** `ios/Runner.xcodeproj/project.pbxproj` is inspected
- **THEN** it contains no `DEVELOPMENT_TEAM` assignment with a non-empty value

### Requirement: The iOS project tracks Flutter's required migrations
The committed `ios/` project SHALL be the state Flutter's toolchain produces for the pinned SDK, including the UIScene lifecycle migration and Swift Package Manager integration, so that a build does not rewrite tracked files.

#### Scenario: UIScene lifecycle is adopted
- **WHEN** `ios/Runner/AppDelegate.swift` and `ios/Runner/Info.plist` are inspected
- **THEN** the app delegate registers plugins through the implicit-engine delegate and `Info.plist` declares `UIApplicationSceneManifest`

#### Scenario: A build leaves the project unchanged
- **WHEN** an iOS build is run against a clean working tree
- **THEN** no tracked file under `ios/` is modified by the build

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

### Requirement: Native frameworks are embedded and signed from ios/Frameworks
The iOS Runner target SHALL have a Run Script build phase that globs the xcframeworks under `ios/Frameworks/`. For each xcframework, the phase SHALL copy the `.framework` of the slice that matches the SDK being built (`$PLATFORM_NAME`) into the app's `Frameworks/` folder, and SHALL sign it with `EXPANDED_CODE_SIGN_IDENTITY`. The phase SHALL NOT hold a static list of library names, and SHALL set `alwaysOutOfDate = 1` so dependency analysis does not skip it. It SHALL fail the build when copying or signing fails.

When `ios/Frameworks/` holds no xcframework, or none has a slice for the SDK being built, the phase SHALL copy nothing and succeed, so that a checkout without the native libraries still builds the viewer.

The phase SHALL also remove from the app's `Frameworks/` folder every framework it embedded in an earlier build whose xcframework is no longer under `ios/Frameworks/`. Xcode's incremental build reuses the app bundle and the phase declares no outputs Xcode could clean, so without this a removed or renamed xcframework would leave its old, signed binary in the app: a build meant to have no Piper library would still load one. The phase SHALL record what it embedded in the target's temporary build directory, not in the app bundle, and SHALL NOT remove a framework it did not embed, such as Flutter's own.

The phase SHALL NOT take part in Swift Package Manager integration, and SHALL NOT introduce CocoaPods on iOS.

#### Scenario: A device build embeds and signs the frameworks
- **WHEN** `fvm flutter build ios` is run with `ios/Frameworks/piper_plus.xcframework` present
- **THEN** the build succeeds, `Runner.app/Frameworks/piper_plus.framework/piper_plus` exists, and `codesign --verify` succeeds on it

#### Scenario: A simulator build embeds the simulator slice
- **WHEN** the app is built for the iOS Simulator with the xcframeworks present
- **THEN** `Runner.app/Frameworks/` holds the simulator slice of each xcframework

#### Scenario: A build without xcframeworks still succeeds
- **WHEN** an iOS build is run with no xcframework under `ios/Frameworks/`
- **THEN** the embed phase copies nothing, exits successfully, and the build succeeds

#### Scenario: The phase holds no static library list
- **WHEN** the embed phase definition in `project.pbxproj` is inspected
- **THEN** `inputPaths` and `outputPaths` are both empty, no individual framework name appears in `shellScript`, and `alwaysOutOfDate = 1` is set

#### Scenario: The project file still parses
- **WHEN** `xcodebuild -list -project ios/Runner.xcodeproj` is run after the phase is added
- **THEN** it lists the targets without a parse error

#### Scenario: A removed xcframework does not survive an incremental build
- **WHEN** the app is built with `ios/Frameworks/piper_plus.xcframework`, the xcframework is then removed, and the app is built again without cleaning
- **THEN** `Runner.app/Frameworks/` no longer holds `piper_plus.framework`, and Flutter's frameworks are still present

### Requirement: The app's minimum OS is not below that of any embedded framework
For every build configuration, the iOS Runner's `IPHONEOS_DEPLOYMENT_TARGET` SHALL be at least the `MinimumOSVersion` declared by every slice of every xcframework under `ios/Frameworks/`. The embed phase ships these frameworks in every iOS build. A framework that requires a newer OS than the app is rejected by App Store and TestFlight validation, and cannot be loaded at all on an older OS.

#### Scenario: The deployment target covers every framework
- **WHEN** `IPHONEOS_DEPLOYMENT_TARGET` in `project.pbxproj` is compared with the `MinimumOSVersion` in the `Info.plist` of every framework under `ios/Frameworks/`
- **THEN** no build configuration's deployment target is lower than any framework's minimum OS

### Requirement: The LAME framework build is documented
The LAME framework is built separately by `scripts/build_lame_ios.sh` and checked by `scripts/test/verify_lame_ios.sh`. It decodes MP3 reference voices for Irodori-TTS on iOS. A build without it still builds and synthesizes with WAVE references; only an MP3 reference fails, naming the build script. The iOS build documentation SHALL state how to build and check the framework, that it stays in `ios/Frameworks/` for an app build that uses MP3 reference voices, and that it is optional otherwise.

#### Scenario: The LAME framework build is discoverable
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it names `scripts/build_lame_ios.sh` and `scripts/test/verify_lame_ios.sh`, says to keep the framework in `ios/Frameworks/` when MP3 reference voices are wanted, and says that a build without it still synthesizes with WAVE references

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

### Requirement: Background audio is the only declared background mode
The iOS app SHALL declare audio as a background mode, so that the system lets read-aloud playback continue when the app is not in front. It SHALL NOT declare any other background mode.

#### Scenario: The background mode is declared
- **WHEN** the iOS app's `Info.plist` is inspected
- **THEN** `UIBackgroundModes` contains exactly `audio`

### Requirement: Background playback and its limits are documented
The iOS documentation SHALL state that generated audio plays while the screen is locked, which controls work from the lock screen and headphones, that playback pauses at a segment with no audio while the app is in the background, and that playback ends at the end of the episode.

#### Scenario: The reader looks up locked-screen listening
- **WHEN** a reader opens the read-aloud section of the iOS documentation
- **THEN** it explains how to generate the whole episode first and listen with the screen off, and what happens at a segment that has not been generated
