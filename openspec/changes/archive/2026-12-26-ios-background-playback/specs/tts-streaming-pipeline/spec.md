# Spec Delta

## ADDED Requirements

### Requirement: A pause between segments holds playback
When playback is paused while no segment is sounding, whether in the gap between two segments or while waiting for a segment to be generated, the system SHALL NOT start the next segment until playback is resumed. A synthesis already in progress SHALL be allowed to finish and its audio SHALL be stored. Stop SHALL end a held playback immediately.

#### Scenario: Pause in the gap between two segments
- **WHEN** the user pauses after segment 3 has finished and before segment 4 starts
- **THEN** segment 4 does not start and `TtsPlaybackState` stays `paused`

#### Scenario: Resume from a held gap
- **WHEN** the user resumes from that pause
- **THEN** segment 4 starts from its beginning, segment 3 is not replayed, and `TtsPlaybackState` changes to `playing`

#### Scenario: Pause while waiting for generation
- **WHEN** the user pauses in the `waiting` state and the segment's synthesis then finishes
- **THEN** its audio is stored but not played until the user resumes

#### Scenario: Stop while held
- **WHEN** the user stops playback during a held pause
- **THEN** playback ends, the state becomes `stopped`, and the temporary files are cleaned up
