# Spec Delta

## MODIFIED Requirements

### Requirement: Stop playback
The system SHALL support stopping playback. Stop SHALL halt audio, end the current playback run, clear the highlight, and clean up temporary files. Temporary file cleanup SHALL complete before the playback state transitions to "stopped". Cleanup SHALL be resilient to files that have already been deleted by external processes. Where the next playback begins is determined by the playback start position of `tts-playback`.

#### Scenario: Stop during playback
- **WHEN** the user presses the stop button while audio is playing
- **THEN** audio stops, the playback run ends, highlight is cleared, and temporary files are cleaned up

#### Scenario: Stop during pause
- **WHEN** the user presses the stop button while audio is paused
- **THEN** audio stops, the playback run ends, highlight is cleared, and temporary files are cleaned up

#### Scenario: Cleanup completes before state transition
- **WHEN** playback stops (by user action or end of segments)
- **THEN** temporary file cleanup completes before `TtsPlaybackState` transitions to `stopped`

#### Scenario: Cleanup handles already-deleted files
- **WHEN** playback stops and some temporary files have already been deleted by external processes
- **THEN** cleanup completes without error, remaining files are deleted

### Requirement: Text position-based playback start
The system SHALL support starting playback from a specific text position. When playback starts from a text selection, it SHALL start from the segment containing the selection start offset. The segment SHALL be the one with the largest offset <= the start position among the segments of the current text, whether or not it has stored audio. Which position applies SHALL be determined by the playback start position of `tts-playback`.

#### Scenario: Start from selected text position
- **WHEN** the user has selected text starting at offset 19 and presses play
- **THEN** playback begins from the segment of the current text with the largest offset <= 19

#### Scenario: Start without a selection
- **WHEN** no text is selected and the user presses play in the middle of an episode with stored audio
- **THEN** playback starts from the stopped sentence if it is visible, and otherwise from the visible text

#### Scenario: Start from beginning when no selection
- **WHEN** no text is selected, no stopped sentence is remembered, the beginning of the episode is displayed, and the user presses play
- **THEN** playback starts from segment 0
