# Spec Delta

## ADDED Requirements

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
