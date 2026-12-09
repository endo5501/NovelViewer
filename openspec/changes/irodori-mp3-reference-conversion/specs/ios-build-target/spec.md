## ADDED Requirements

### Requirement: The LAME framework build is documented
The LAME framework is built separately by `scripts/build_lame_ios.sh` and checked by `scripts/test/verify_lame_ios.sh`. It decodes MP3 reference voices for Irodori-TTS on iOS. A build without it still builds and synthesizes with WAVE references; only an MP3 reference fails, naming the build script. The iOS build documentation SHALL state how to build and check the framework, that it stays in `ios/Frameworks/` for an app build that uses MP3 reference voices, and that it is optional otherwise.

#### Scenario: The LAME framework build is discoverable
- **WHEN** a developer reads the project's iOS build documentation
- **THEN** it names `scripts/build_lame_ios.sh` and `scripts/test/verify_lame_ios.sh`, says to keep the framework in `ios/Frameworks/` when MP3 reference voices are wanted, and says that a build without it still synthesizes with WAVE references
