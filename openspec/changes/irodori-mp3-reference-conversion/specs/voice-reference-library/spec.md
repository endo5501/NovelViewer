## REMOVED Requirements

### Requirement: Voice file enumeration
**Reason**: Its rule that the speech.cpp variant of Irodori-TTS lists `.wav` files only no longer holds: that variant now converts MP3 to WAVE and accepts both. The requirement is replaced by "Voice files are enumerated by the extensions the engine accepts", which states the same enumeration without the per-runtime exception.
**Migration**: None for readers. MP3 files in `voices/` now appear in the list for the speech.cpp variants as well.

## ADDED Requirements

### Requirement: Voice files are enumerated by the extensions the engine accepts
The system SHALL enumerate audio files in the `voices` directory filtered by the extensions the engine in use accepts as a reference voice. Qwen3-TTS and every variant of Irodori-TTS accept `.wav` and `.mp3`, whichever runtime the variant runs on. The enumeration SHALL return file names sorted alphabetically (case-insensitive), from the top-level `voices` directory only. Files the engine does not accept SHALL be left in the directory untouched.

#### Scenario: List audio files in voices directory
- **WHEN** the voices directory contains files `sample_a.wav`, `narrator.mp3`, `readme.txt`, and `voice_b.wav`, and the engine in use accepts `.wav` and `.mp3`
- **THEN** the enumeration returns `["narrator.mp3", "sample_a.wav", "voice_b.wav"]` (sorted, filtered)

#### Scenario: MP3 files are listed for the speech.cpp engine
- **WHEN** the voices directory contains `sample_a.wav`, `narrator.mp3` and `voice_b.wav`, and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** the enumeration returns `["narrator.mp3", "sample_a.wav", "voice_b.wav"]`

#### Scenario: Unaccepted files stay in the directory
- **WHEN** the voices directory contains `sample_a.wav` and `notes.txt`
- **THEN** the enumeration returns `["sample_a.wav"]`, and `notes.txt` remains in the directory

#### Scenario: Subdirectories are not listed
- **WHEN** the voices directory contains `sample_a.wav` and a subdirectory `old/` holding `voice_c.wav`
- **THEN** the enumeration returns `["sample_a.wav"]`

#### Scenario: Empty voices directory
- **WHEN** the voices directory contains no supported audio files
- **THEN** the enumeration returns an empty list

#### Scenario: Voices directory does not exist
- **WHEN** the voices directory does not exist at enumeration time
- **THEN** the system creates the directory and returns an empty list

## MODIFIED Requirements

### Requirement: A stored reference voice the engine cannot read is treated as none
When the reference voice the reader selected, or one stored for a segment, has an extension the engine in use does not accept, synthesis SHALL proceed without a reference voice. This matches what the voice selector shows, since it lists only accepted files and shows such a selection as none. The stored selection SHALL NOT be rewritten, so the reader keeps it on a platform whose engine accepts it.

#### Scenario: A stored MP3 selection on iOS
- **WHEN** the reader's stored reference voice is `narrator.mp3` and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** synthesis uses `narrator.mp3`, converted to WAVE, and the selector shows `narrator.mp3`

#### Scenario: A segment's stored MP3 reference on iOS
- **WHEN** a segment stores `narrator.mp3` as its reference voice and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** that segment is synthesized with `narrator.mp3` as its reference voice

#### Scenario: A stored selection with an unaccepted extension
- **WHEN** the reader's stored reference voice is `narrator.ogg` and the engine in use does not accept `.ogg`
- **THEN** synthesis runs without a reference voice, the selector shows none, and the stored value remains `narrator.ogg`

#### Scenario: The same selection on the desktop
- **WHEN** the reader's stored reference voice is `narrator.mp3` and the engine in use accepts `.mp3`
- **THEN** synthesis uses `narrator.mp3`
