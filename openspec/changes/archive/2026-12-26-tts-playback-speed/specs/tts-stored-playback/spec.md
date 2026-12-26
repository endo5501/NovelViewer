# Spec Delta

## ADDED Requirements

### Requirement: Playback controls fit the text viewer
The playback controls SHALL fit within the width of the text viewer in every playback state, down to a width of 320 logical pixels. The space beside them SHALL leave the text beneath it operable.

#### Scenario: Controls fit a narrow viewer
- **WHEN** playback is waiting for generation and the text viewer is 320 logical pixels wide
- **THEN** the loading indicator, generation progress, speed control, pause button and stop button are all displayed without overflowing

#### Scenario: Text beside the controls
- **WHEN** the reader presses the text to the left of the displayed controls
- **THEN** the press reaches the text

## MODIFIED Requirements

### Requirement: Playback controls for stored audio
The system SHALL display playback controls when TTS audio exists for the current episode (status "partial" or "completed"). Controls SHALL include: a play button, a delete button. During playback, controls SHALL change to: a pause button, a stop button. During the waiting state (playback caught up to generation), a loading indicator SHALL be displayed alongside the pause and stop buttons. A speed control SHALL be displayed only while playback is playing, paused or waiting.

#### Scenario: Show play and delete buttons when audio ready
- **WHEN** the user views an episode with TTS audio (status "partial" or "completed")
- **THEN** a play button and a delete button are displayed

#### Scenario: Show pause and stop during playback
- **WHEN** audio is currently playing
- **THEN** a pause button and a stop button are displayed

#### Scenario: Show resume and stop during pause
- **WHEN** audio is currently paused
- **THEN** a play (resume) button and a stop button are displayed

#### Scenario: Show loading indicator during waiting state
- **WHEN** playback has caught up to generation and is waiting for the next segment
- **THEN** a loading indicator is displayed alongside the pause and stop buttons

#### Scenario: Show the speed control during playback
- **WHEN** playback is playing, paused or waiting
- **THEN** the speed control is displayed to the left of the pause or resume button

#### Scenario: No speed control while stopped
- **WHEN** no audio is playing or paused
- **THEN** the speed control is not displayed
