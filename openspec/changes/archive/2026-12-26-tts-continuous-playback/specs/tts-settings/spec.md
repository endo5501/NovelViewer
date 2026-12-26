# Spec Delta

## ADDED Requirements

### Requirement: Continue into the next episode setting
The TTS settings tab SHALL include a switch, labelled "次の話を続けて再生" in Japanese and localized in every supported language, that turns continuous playback on or off. It SHALL be available whichever engine is selected and on every platform where TTS is available. The value SHALL be persisted and restored when the application starts. The default SHALL be off.

#### Scenario: Default is off
- **WHEN** the application starts with no stored value for this setting
- **THEN** the switch is off and playback ends at the end of an episode

#### Scenario: Value persists across restarts
- **WHEN** the user turns the switch on and restarts the application
- **THEN** the switch is on

#### Scenario: Shown for every engine
- **WHEN** the user switches between the available engines in the TTS settings tab
- **THEN** the switch stays displayed and keeps its value
