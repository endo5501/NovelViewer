# Spec Delta

## MODIFIED Requirements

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

### Requirement: Playback stops on page navigation
The system SHALL stop playback when the user manually navigates to a different episode. Navigation actions include selecting a different file in the file browser. A change of episode made by the playback itself, as defined by the tts-continuous-playback capability, SHALL NOT stop playback.

#### Scenario: Stop playback on episode change
- **WHEN** the user selects a different episode while audio is playing
- **THEN** playback stops, highlight is cleared, and temporary files are cleaned up

#### Scenario: Playback moves to the next episode by itself
- **WHEN** playback reaches the end of an episode and continues into the next one
- **THEN** the displayed episode changes and playback goes on
