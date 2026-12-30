# Spec Delta

## ADDED Requirements

### Requirement: Episode sample rate follows the engine in use
The system SHALL set the `tts_episodes.sample_rate` column to the sample rate of the currently active TTS engine when creating an episode from the edit screen. The edit dialog SHALL resolve the active engine configuration via `TtsEngineConfig.resolveFromRef` and pass `config.sampleRate` to `loadSegments()`. The system SHALL NOT hard-code the sample rate. For the Irodori-TTS engine the value SHALL be 48000, and for the Piper engine the value SHALL be 22050.

#### Scenario: Episode created while Piper engine is active

- **WHEN** the active TTS engine is Piper (22050 Hz) and the edit screen creates an episode (via any segment operation that triggers episode creation)
- **THEN** the episode's `sample_rate` column is 22050

#### Scenario: Episode created while Irodori-TTS engine is active

- **WHEN** the active TTS engine is Irodori-TTS (48000 Hz) and the edit screen creates an episode
- **THEN** the episode's `sample_rate` column is 48000

#### Scenario: Controller stores the sample rate passed to loadSegments

- **WHEN** `loadSegments()` is called with a given sample rate and a segment operation subsequently creates the episode
- **THEN** the created episode's `sample_rate` column equals the value passed to `loadSegments()`

## MODIFIED Requirements

### Requirement: Per-segment reference audio selection
Each segment SHALL have a reference audio selector defaulting to the global reference audio from settings, when the engine in use synthesizes from a reference voice (Irodori-TTS). The user SHALL be able to change the reference audio for individual segments. The available options SHALL include "設定値" (use global setting), all audio files from the voices directory, and "なし" (no reference audio). If a previously selected reference audio file no longer exists on disk, the selector SHALL display "無し" and treat the segment as having no reference audio.

When the engine in use does not use a reference voice (Piper), the selector SHALL NOT be displayed in any row, because a choice there would have no effect on the audio. A per-segment value already stored SHALL be kept unchanged in the database, so it applies again if the reader switches back to an engine that uses it.

#### Scenario: Default reference audio from settings
- **WHEN** the edit dialog opens with an engine that uses a reference voice, and a segment has no per-segment ref_wav_path set
- **THEN** the reference audio selector shows "設定値" indicating the global setting will be used

#### Scenario: Change reference audio for a segment
- **WHEN** the user selects a different reference audio file for a segment
- **THEN** the ref_wav_path is persisted to the segment's DB record immediately

#### Scenario: Reference audio file deleted from disk
- **WHEN** a segment's ref_wav_path points to a file that no longer exists on disk
- **THEN** the selector displays "無し" and generation SHALL use no reference audio

#### Scenario: No selector with an engine that ignores reference audio
- **WHEN** the edit dialog opens while the engine in use is Piper
- **THEN** no row displays a reference audio selector, and the other row controls (status, text, memo, play, regenerate, delete) are displayed as before

#### Scenario: A stored per-segment value survives while hidden
- **WHEN** a segment has ref_wav_path set, and the edit dialog is opened and closed while the engine in use is Piper
- **THEN** the segment's ref_wav_path in the database is unchanged

## REMOVED Requirements

### Requirement: Episode sample rate reflects active engine
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Episode sample rate follows the engine in use」が引き継ぐ。
