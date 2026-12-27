## Purpose

User selection between TTS engines (Irodori-TTS / Piper). Defines the `TtsEngineType` enum, persists the choice via SharedPreferences (default Irodori-TTS on the desktop, Piper on iOS), exposes a Riverpod provider, offers only the engines the platform runs and resolves an unsupported or retired stored choice to the platform's default engine without rewriting it, swaps the engine-specific settings panel with a SegmentedButton, and provides a Piper model dropdown when Piper is active.

## Requirements

### Requirement: TTS engine type enum
The system SHALL define a `TtsEngineType` enum with two values: `piper` (label "Piper") and `irodori` (label "Irodori-TTS"). The default engine type SHALL be `piper` on iOS and `irodori` on every other platform.

#### Scenario: Enum values
- **WHEN** accessing `TtsEngineType.piper`
- **THEN** label is "Piper"

#### Scenario: Irodori enum value
- **WHEN** accessing `TtsEngineType.irodori`
- **THEN** label is "Irodori-TTS"

#### Scenario: Enum default
- **WHEN** no engine type has been persisted on a desktop platform
- **THEN** the default is `TtsEngineType.irodori`

#### Scenario: Enum default on iOS
- **WHEN** no engine type has been persisted on iOS
- **THEN** the default is `TtsEngineType.piper`

### Requirement: TTS engine type persistence
The system SHALL persist the selected TTS engine type using SharedPreferences with key `tts_engine_type`. The stored value SHALL be the enum name (`"piper"` or `"irodori"`). A stored value that names no current engine, such as `"qwen3"` from an earlier version, SHALL be read as the default engine, and SHALL NOT be rewritten until the user selects an engine.

#### Scenario: Persist engine type selection
- **WHEN** the user selects "Piper"
- **THEN** the value `"piper"` is saved to SharedPreferences under key `tts_engine_type`

#### Scenario: Persist irodori selection
- **WHEN** the user selects "Irodori-TTS"
- **THEN** the value `"irodori"` is saved to SharedPreferences under key `tts_engine_type`

#### Scenario: Restore engine type on startup
- **WHEN** the application starts with `tts_engine_type` set to `"irodori"`
- **THEN** the engine type provider returns `TtsEngineType.irodori`

#### Scenario: Default engine type for new installation
- **WHEN** the application starts on a desktop platform with no `tts_engine_type` in SharedPreferences
- **THEN** the engine type provider returns `TtsEngineType.irodori`

#### Scenario: A stored choice of the retired engine
- **WHEN** the application starts on a desktop platform with `tts_engine_type` set to `"qwen3"`
- **THEN** the engine type provider returns `TtsEngineType.irodori`, and no error is shown

#### Scenario: iOS keeps using Piper
- **WHEN** the application starts on iOS with no `tts_engine_type`, or with it set to `"qwen3"`
- **THEN** the engine type provider returns `TtsEngineType.piper`, and the stored value is unchanged

### Requirement: TTS engine type provider
The system SHALL provide a `ttsEngineTypeProvider` (Riverpod NotifierProvider) that exposes the current engine type and a `setEngineType(TtsEngineType)` method for updating and persisting the selection.

#### Scenario: Read current engine type
- **WHEN** `ttsEngineTypeProvider` is watched
- **THEN** it returns the currently persisted `TtsEngineType`

#### Scenario: Update engine type
- **WHEN** `ttsEngineTypeProvider.notifier.setEngineType(TtsEngineType.piper)` is called
- **THEN** the state changes to `TtsEngineType.piper` and the value is persisted

### Requirement: Piper model selection setting
The TTS settings tab SHALL include a dropdown selector for choosing a piper model when the piper engine is selected. The initial available model SHALL be `ja_JP-tsukuyomi-chan-medium`. The selected model name SHALL be persisted using SharedPreferences with key `piper_model_name`. The default SHALL be `ja_JP-tsukuyomi-chan-medium`.

#### Scenario: Display piper model selector
- **WHEN** the piper engine is selected in settings
- **THEN** a dropdown displays available piper models with `ja_JP-tsukuyomi-chan-medium` as the default selection

#### Scenario: Persist piper model selection
- **WHEN** the user selects a different piper model
- **THEN** the model name is persisted to SharedPreferences under key `piper_model_name`

### Requirement: Audio made with a retired engine stays playable
Audio already generated with an engine or model this version no longer offers SHALL be played, exported and transferred as before, at the sample rate stored with it. The system SHALL NOT discard it or generate it again because its engine was retired.

#### Scenario: Play an episode generated with Qwen3-TTS
- **WHEN** the reader plays an episode whose audio was generated with Qwen3-TTS at 24000 Hz
- **THEN** the stored audio is played at its normal speed and pitch, and nothing is generated

#### Scenario: Continue a partly generated episode
- **WHEN** the reader plays an episode whose first segments were generated with Qwen3-TTS and whose remaining segments have no audio
- **THEN** the first segments play from the stored audio, and the remaining segments are generated with the engine in use and play at their own sample rate

### Requirement: Engine selector and engine settings in the TTS settings tab
The TTS settings tab SHALL display a `SegmentedButton<TtsEngineType>` at the top of the tab, before all other settings, listing only the engines the platform supports, in the order Irodori-TTS, Piper. Selecting an engine SHALL show only the settings relevant to that engine. Where the platform supports a single engine, the selector SHALL NOT be displayed, since it would offer no choice, and that engine's settings SHALL be shown directly.

#### Scenario: Display engine selector
- **WHEN** the user opens the TTS settings tab on a platform that supports both engines
- **THEN** a SegmentedButton with "Irodori-TTS" and "Piper" is displayed at the top

#### Scenario: No selector where one engine is supported
- **WHEN** the TTS settings tab is opened on a platform where only Piper is supported
- **THEN** no engine selector is displayed, and the Piper settings are shown at the top of the tab

#### Scenario: Select piper engine shows piper settings
- **WHEN** the user selects "Piper"
- **THEN** the tab displays piper model selector, piper model download section, and synthesis parameter sliders (lengthScale, noiseScale, noiseW)

#### Scenario: Select irodori engine shows irodori settings
- **WHEN** the user selects "Irodori-TTS"
- **THEN** the tab displays the Irodori model download section and voice reference selector

#### Scenario: Select irodori engine hides piper settings
- **WHEN** the user selects "Irodori-TTS"
- **THEN** the piper-specific settings (piper model, piper parameters) are NOT displayed

#### Scenario: Select piper engine hides irodori settings
- **WHEN** the user selects "Piper"
- **THEN** the Irodori model download section and voice reference selector are NOT displayed

#### Scenario: Both engines are offered on iOS
- **WHEN** the user opens the TTS settings tab on iOS
- **THEN** the selector offers "Irodori-TTS" and "Piper"

### Requirement: The engine in use is always one the platform supports
Every consumer that acts on the selected engine — the settings tab, the TTS controls bar, the edit dialog, model readiness and the engine configuration — SHALL use the selected engine only when the platform supports it. When the persisted engine is unsupported on the running platform, the engine in use SHALL be the first supported engine in the order Irodori-TTS, Piper. The persisted value SHALL NOT be rewritten by this resolution, so a reader who shares preferences across platforms, or restores them from a desktop backup, keeps their desktop choice there.

Selecting an engine in the settings tab SHALL persist that engine as before.

#### Scenario: Irodori-TTS persisted on iOS is used as is
- **WHEN** the application runs on iOS with `tts_engine_type` persisted as `"irodori"`
- **THEN** the engine in use is `irodori`

#### Scenario: A supported persisted engine is used as is
- **WHEN** the application runs on a desktop platform with `tts_engine_type` persisted as `"irodori"`
- **THEN** the engine in use is `irodori`

#### Scenario: An unsupported persisted engine resolves without being rewritten
- **WHEN** the application runs on a platform that supports only Piper, with `tts_engine_type` persisted as `"irodori"`
- **THEN** the engine in use is `piper`, and `tts_engine_type` still holds `"irodori"`
