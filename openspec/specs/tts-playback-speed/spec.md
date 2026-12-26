# tts-playback-speed Specification

## Purpose

Lets the listener hear read-aloud audio faster than it was generated, without generating it again, and keeps the chosen speed for later listening.

## Requirements

### Requirement: The listener chooses the read-aloud speed
The system SHALL offer the read-aloud speeds 1.0, 1.25, 1.5, 1.75 and 2.0 times in a menu opened from the playback controls. The control that opens the menu SHALL show the speed in force, and the menu SHALL mark it.

#### Scenario: Choose a speed during playback
- **WHEN** an episode is playing at 1.0 times and the listener opens the menu and chooses 1.5 times
- **THEN** the menu closes, the control shows 1.5 times, and playback goes on at that speed

#### Scenario: Menu marks the current speed
- **WHEN** the speed is 1.25 times and the listener opens the menu
- **THEN** the five speeds are listed and 1.25 times is marked

#### Scenario: Menu closed without a choice
- **WHEN** the listener opens the menu and presses outside it
- **THEN** the speed is unchanged and playback is not stopped

### Requirement: The speed applies to stored audio at an unchanged pitch
Playback SHALL sound at the chosen speed with the pitch of the voice unchanged. The speed SHALL apply to audio from every engine, whether it was stored earlier or is generated during playback, and SHALL NOT cause any audio to be generated again or altered in storage.

#### Scenario: Audio generated before the speed was chosen
- **WHEN** an episode's audio was generated earlier and the listener plays it at 1.5 times
- **THEN** the stored audio plays at 1.5 times, no segment is generated, and the stored audio is unchanged

#### Scenario: Audio generated during playback
- **WHEN** the speed is 1.5 times and playback reaches a segment that is generated only then
- **THEN** that segment also plays at 1.5 times

### Requirement: A speed change takes effect at once without changing the playback state
A newly chosen speed SHALL apply to the segment being played, from the position it has reached. Choosing a speed SHALL NOT start, pause, stop or restart playback.

#### Scenario: Change in the middle of a segment
- **WHEN** the listener chooses another speed while a segment is sounding
- **THEN** the rest of that segment plays at the new speed, without going back to its beginning

#### Scenario: Change while paused
- **WHEN** the listener chooses another speed while playback is paused
- **THEN** playback stays paused, and on resuming continues from the paused position at the new speed

#### Scenario: Change between two segments
- **WHEN** the listener chooses another speed after one segment has finished and before the next one sounds
- **THEN** the finished segment is not heard again and the next one plays at the new speed

### Requirement: The speed holds across segments and episodes
The speed SHALL stay in force from segment to segment, after an interruption by the system, and when playback moves to another episode, whether by itself or by a command.

#### Scenario: Playback goes on into the next episode
- **WHEN** an episode is playing at 1.75 times and playback goes on into the next one
- **THEN** the next episode plays at 1.75 times from its first segment

#### Scenario: Episode changes while the menu is open
- **WHEN** playback moves to the next episode while the speed menu is open, and the listener then chooses a speed
- **THEN** the chosen speed applies to the episode now playing

#### Scenario: Playback resumes after a call
- **WHEN** a phone call interrupts playback at 1.5 times and the audio resumes after it
- **THEN** it resumes at 1.5 times

### Requirement: The speed is remembered
The system SHALL store the chosen speed as one setting shared by all novels and use it for every later playback, including after the app is restarted. The speed SHALL be 1.0 times until one is chosen, and when the stored value is not one of the offered speeds.

#### Scenario: App restarted
- **WHEN** the listener chooses 1.5 times, restarts the app and plays an episode of another novel
- **THEN** it plays at 1.5 times

#### Scenario: No speed chosen yet
- **WHEN** an episode is played and no speed was ever chosen
- **THEN** it plays at 1.0 times

#### Scenario: Stored value is not offered
- **WHEN** the stored speed is not one of the offered speeds
- **THEN** playback uses 1.0 times and the control shows 1.0 times

### Requirement: Escape closes only the speed menu
While the speed menu is open, Escape SHALL close it and SHALL NOT with the same press stop playback or end a search. A second press SHALL be handled as if the menu had not been open.

#### Scenario: Escape during playback
- **WHEN** an episode is playing, the speed menu is open and Escape is pressed
- **THEN** the menu closes and playback continues

#### Scenario: Second Escape
- **WHEN** Escape is pressed again after the menu has closed, with no search active
- **THEN** playback stops

#### Scenario: Escape with a search active
- **WHEN** a search is active, the speed menu is open and Escape is pressed
- **THEN** the menu closes and the search stays active

### Requirement: The speed affects read-aloud playback only
Exported MP3 files, audio handed over through Google Drive, and previews in the TTS edit screen SHALL keep the speed the audio was generated at.

#### Scenario: Export with a faster speed chosen
- **WHEN** the speed is 2.0 times and an episode is exported to MP3
- **THEN** the exported audio has the speed it was generated at

#### Scenario: Preview in the edit screen
- **WHEN** the speed is 2.0 times and a segment is previewed in the TTS edit screen
- **THEN** it plays at the speed it was generated at
