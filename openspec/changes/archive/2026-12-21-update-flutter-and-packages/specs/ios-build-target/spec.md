## MODIFIED Requirements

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
