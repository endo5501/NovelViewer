## Purpose

Playback of TTS-generated audio that has been stored to the per-folder `tts_audio.db`. Covers the controls UI, sequential segment playback delegated to the shared `SegmentPlayer`, partial-episode handling that waits for in-progress generation, pause/resume/stop semantics, text-position-based start, highlight + auto-page-turn integration, and deletion of stored audio.

## Requirements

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

### Requirement: Sequential segment playback from database
The system SHALL play stored audio by retrieving WAV BLOBs from the `tts_segments` table in segment_index order. For each segment, the system SHALL write the WAV BLOB to a temporary file and delegate playback (including state transitions, drain handling, and `pause`-not-`stop` semantics) to a shared `SegmentPlayer`. When the current segment finishes, the next segment is loaded and played. If the next segment has not yet been generated, the system SHALL wait for generation to complete before proceeding. The exception is iOS while the app is in the background, where playback SHALL pause instead, as defined by the tts-background-playback capability. Playback SHALL work with both "partial" and "completed" episodes.

#### Scenario: Play all segments in order
- **WHEN** playback starts for a completed episode with 15 segments
- **THEN** segments are played sequentially from segment 0 to segment 14 via the `SegmentPlayer`

#### Scenario: Play partial episode and continue with generation
- **WHEN** playback starts for a partial episode with 5 of 15 segments stored
- **THEN** segments 0-4 are played from the database, then playback waits for and plays segments 5-14 as they are generated

#### Scenario: Partial episode in the background on iOS
- **WHEN** playback of a partial episode reaches a segment that is not stored while the iOS app is in the background
- **THEN** playback pauses at that segment instead of waiting for it to be generated

#### Scenario: Playback reaches end of segments
- **WHEN** the last segment finishes playing (after the buffer drain delay handled by the `SegmentPlayer`) and playback does not continue into another episode as defined by the tts-continuous-playback capability
- **THEN** playback stops, the state returns to "stopped", and the highlight is cleared

#### Scenario: Temporary files cleaned up after playback
- **WHEN** playback stops (by user action or end of segments)
- **THEN** temporary WAV files created during playback are deleted

### Requirement: Waiting state in playback state enum
The `TtsPlaybackState` enum SHALL include a `waiting` value in addition to `stopped`, `playing`, and `paused`. The `waiting` state indicates that playback has caught up to generation and is waiting for the next segment to become available.

#### Scenario: Playback state transitions to waiting
- **WHEN** the current segment finishes playing and the next segment is not yet in the database
- **THEN** `TtsPlaybackState` transitions from `playing` to `waiting`

#### Scenario: Playback state transitions from waiting to playing
- **WHEN** the next segment becomes available in the database while in `waiting` state
- **THEN** `TtsPlaybackState` transitions from `waiting` to `playing`

### Requirement: Pause and resume playback
The system SHALL support pausing and resuming audio playback. Pause SHALL stop audio at the current position within a segment. Resume SHALL continue from the paused position.

#### Scenario: Pause during playback
- **WHEN** the user presses the pause button while audio is playing
- **THEN** audio pauses at the current position and the state changes to "paused"

#### Scenario: Resume from paused position
- **WHEN** the user presses the play button while audio is paused
- **THEN** audio resumes from the paused position and the state changes to "playing"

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

### Requirement: Text highlight during stored playback
The system SHALL highlight the currently playing sentence during playback using the existing TTS highlight mechanism. The highlight range SHALL be set based on the segment's `text_offset` and `text_length` stored in the database.

#### Scenario: Highlight updates per segment
- **WHEN** segment N starts playing (text_offset=8, text_length=11)
- **THEN** the TTS highlight range is set to TextRange(start: 8, end: 19)

#### Scenario: Highlight cleared on stop
- **WHEN** playback is stopped
- **THEN** the TTS highlight range is cleared (set to null)

### Requirement: Auto page turn during stored playback
The system SHALL automatically navigate to the page containing the currently highlighted text during playback, reusing the existing auto page turn mechanism.

#### Scenario: Auto page turn when segment is on next page
- **WHEN** the current segment's text is on a different page than the current display
- **THEN** the viewer navigates to the page containing the highlighted text

### Requirement: Delete stored audio
The system SHALL provide a delete button to remove all stored TTS audio for the current episode. When the user presses the delete button, the system SHALL display a confirmation dialog before proceeding. Deletion SHALL only occur if the user confirms. Deletion SHALL remove the episode record and all segments from the database.

#### Scenario: Delete audio for episode with confirmation
- **WHEN** the user presses the delete button for an episode with stored audio
- **THEN** a confirmation dialog is displayed asking whether to delete the audio data

#### Scenario: Confirm deletion
- **WHEN** the user confirms deletion in the confirmation dialog
- **THEN** the episode record and all segments are deleted, and the UI returns to showing the "読み上げ音声生成" button

#### Scenario: Cancel deletion
- **WHEN** the user cancels in the confirmation dialog
- **THEN** the audio data is not deleted and the UI remains unchanged

### Requirement: Audio buffer drain before stop on last segment
The buffer drain handling on the last segment SHALL be implemented inside the shared `SegmentPlayer`, not duplicated in the playback controller. The wait duration SHALL be configurable via the `SegmentPlayer.bufferDrainDelay` parameter, with a default of 500ms. The `TtsStreamingController` constructor SHALL accept a `bufferDrainDelay` parameter that propagates to its underlying `SegmentPlayer`, preserving existing test fixtures (`bufferDrainDelay: Duration.zero`). If the user stops playback during the buffer drain delay, the delay SHALL be skipped and stop SHALL proceed immediately.

#### Scenario: Last segment waits for buffer drain before stop
- **WHEN** the last segment finishes playback (completed state is received)
- **THEN** the `SegmentPlayer` waits for the configured buffer drain delay before calling its internal stop/pause sequence, ensuring the audio output device finishes playing all buffered samples

#### Scenario: Buffer drain delay is zero in tests
- **WHEN** `TtsStreamingController` is constructed with `bufferDrainDelay: Duration.zero`
- **THEN** the underlying `SegmentPlayer` is configured with `Duration.zero`, allowing tests to complete quickly

#### Scenario: Buffer drain skipped on user stop
- **WHEN** the user stops playback while the buffer drain delay is pending after the last segment
- **THEN** the `SegmentPlayer.stop()` skips the delay and stop proceeds immediately

#### Scenario: Intermediate segments play without drain delay
- **WHEN** an intermediate segment finishes playback and the next segment is ready
- **THEN** the `SegmentPlayer` proceeds to load the next segment after the configured drain delay (which is 500ms by default and `Duration.zero` in tests)

### Requirement: Playback stops on page navigation
The system SHALL stop playback when the user manually navigates to a different episode. Navigation actions include selecting a different file in the file browser. A change of episode made by the playback itself, as defined by the tts-continuous-playback capability, SHALL NOT stop playback.

#### Scenario: Stop playback on episode change
- **WHEN** the user selects a different episode while audio is playing
- **THEN** playback stops, highlight is cleared, and temporary files are cleaned up

#### Scenario: Playback moves to the next episode by itself
- **WHEN** playback reaches the end of an episode and continues into the next one
- **THEN** the displayed episode changes and playback goes on

### Requirement: Playback controls fit the text viewer
The playback controls SHALL fit within the width of the text viewer in every playback state, down to a width of 320 logical pixels. The space beside them SHALL leave the text beneath it operable.

#### Scenario: Controls fit a narrow viewer
- **WHEN** playback is waiting for generation and the text viewer is 320 logical pixels wide
- **THEN** the loading indicator, generation progress, speed control, pause button and stop button are all displayed without overflowing

#### Scenario: Text beside the controls
- **WHEN** the reader presses the text to the left of the displayed controls
- **THEN** the press reaches the text
