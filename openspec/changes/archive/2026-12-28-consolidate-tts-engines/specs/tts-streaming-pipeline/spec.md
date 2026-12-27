# Spec Delta

## ADDED Requirements

### Requirement: Single entry point for streaming start
The system SHALL provide a single entry point `TtsStreamingController.start()` that automatically determines the appropriate mode based on existing data. If no episode exists, it SHALL start fresh generation with immediate playback. If an episode exists with matching text_hash, it SHALL begin playing segments using existing audio where available and generating audio on-demand for segments without audio_data. The controller SHALL accept text, fileName, an optional `startOffset`, an optional `resolveRefWavPath` callback, an optional `dictionaryRepository`, and a required `TtsEngineConfig` (typed; either `IrodoriEngineConfig` or `PiperEngineConfig`). All engine-specific parameters (modelDir, sampleRate, refWavPath, dicDir, synthesis parameters) SHALL be carried by the `TtsEngineConfig` rather than as separate `start()` parameters. The `resolveRefWavPath` callback SHALL be used to resolve per-segment ref_wav_path filenames from the database to absolute filesystem paths before passing them to the TTS engine. When a `dictionaryRepository` is provided, the system SHALL apply dictionary substitution to each segment's text when writing new segment records to `tts_segments.text`.

`startOffset` SHALL be interpreted in plain-text coordinates (the text after ruby markup has been replaced by its base text), the same coordinate space as `TextSegment.offset`. The starting segment SHALL be resolved against the segment list produced by segmenting `text`, NOT by querying the stored segment rows in the database, so that a segment with no database row is still a valid start position. When no segment satisfies `offset <= startOffset`, or `startOffset` is null, generation and playback SHALL start from segment 0.

#### Scenario: Start fresh when no episode exists
- **WHEN** `start()` is called for a fileName with no existing episode in the database
- **THEN** the controller creates a new episode, begins generating the first segment, and starts playback as soon as the first segment is ready

#### Scenario: Resume from partial episode
- **WHEN** `start()` is called for a fileName with an existing episode in "partial" status and 5 of 15 segments stored (all with audio_data)
- **THEN** the controller begins playing from segment 0 and starts generating segment 5 onward in parallel

#### Scenario: Play completed episode
- **WHEN** `start()` is called for a fileName with an existing episode in "completed" status and all segments have audio_data
- **THEN** the controller plays all stored segments without starting any generation

#### Scenario: Start from text offset
- **WHEN** `start()` is called with startOffset=120
- **THEN** playback begins from the segment of the freshly segmented text whose offset is the largest value <= 120

#### Scenario: Start from a text offset with no stored segments
- **WHEN** `start()` is called with startOffset=120 for an episode whose database holds no segment rows at all
- **THEN** playback begins from the segment whose offset is the largest value <= 120, generating its audio on demand, rather than from segment 0

#### Scenario: Start from a text offset beyond the stored segments
- **WHEN** `start()` is called with startOffset=900 for an episode whose stored segment rows cover only offsets 0-300
- **THEN** playback begins from the segment of the freshly segmented text whose offset is the largest value <= 900, not from the last stored segment

#### Scenario: Start offset before the first segment falls back to segment 0
- **WHEN** `start()` is called with a startOffset smaller than the first segment's offset
- **THEN** playback begins from segment 0

#### Scenario: Play episode with mixed generation state
- **WHEN** `start()` is called for an episode where segments 0, 2, 3 have audio_data but segment 1 has audio_data=NULL (edited but not regenerated)
- **THEN** segments 0 plays from stored audio, segment 1 is generated on-demand using its DB text and ref_wav_path then played, segments 2 and 3 play from stored audio

#### Scenario: On-demand generation uses segment DB text
- **WHEN** playback reaches a segment with audio_data=NULL whose DB text is "山奥のいっけんや" (edited from original "山奥の一軒家")
- **THEN** the TTS engine receives "山奥のいっけんや" as input for generation

#### Scenario: On-demand generation uses segment ref_wav_path
- **WHEN** playback reaches a segment with audio_data=NULL that has a per-segment ref_wav_path set to "narrator.wav"
- **THEN** the TTS engine uses the resolved absolute path of "narrator.wav" for generation, not the global setting

#### Scenario: On-demand generation resolves ref_wav_path filename to absolute path
- **WHEN** playback reaches a segment with audio_data=NULL and ref_wav_path="custom_voice.wav" in the database, and a resolveRefWavPath callback is provided
- **THEN** the system calls resolveRefWavPath("custom_voice.wav") and passes the resulting absolute path to the TTS engine

#### Scenario: On-demand generation stores NULL ref_wav_path for new segments
- **WHEN** a segment without a DB record is generated on-demand using the global reference audio
- **THEN** the inserted segment record SHALL have ref_wav_path=NULL (indicating "use global setting"), not the resolved full path of the global reference audio

#### Scenario: 新規セグメント作成時に辞書変換済みテキストがDBに保存される
- **WHEN** `start()` が `dictionaryRepository` と共に呼ばれ、辞書に `{surface: "エルリック", reading: "えるりっく"}` が登録されており、「エルリック」を含むセグメントが新規作成される
- **THEN** `tts_segments.text` には「えるりっく」に変換済みのテキストが保存され、TTSエンジンもその変換済みテキストを受け取る

#### Scenario: 辞書なしで呼ばれた場合は変換を行わない
- **WHEN** `start()` が `dictionaryRepository` なし（null）で呼ばれる
- **THEN** セグメントテキストは変換されずにそのままDBに保存され、TTSエンジンに渡される

#### Scenario: 既存セグメント（audio_data=NULL）の再生成は保存済みテキストをそのまま使用する
- **WHEN** 既にDBに `tts_segments.text` が保存されているセグメント（audio_data=NULL）のオンデマンド生成が行われる
- **THEN** 追加の辞書変換は行わず、DBに保存されているテキストをそのままTTSエンジンに渡す

#### Scenario: Start with piper engine config
- **WHEN** `start()` is called with `config: PiperEngineConfig(dicDir: "models/piper/open_jtalk_dic", lengthScale: 0.8, ...)`
- **THEN** the TtsIsolate loads PiperTtsEngine with the specified dictionary path and applies lengthScale=0.8 before synthesis

#### Scenario: Start with irodori engine config
- **WHEN** `start()` is called with `config: IrodoriEngineConfig(refWavPath: "voice.wav", ...)`
- **THEN** the TtsIsolate loads the Irodori-TTS engine and synthesizes in the voice of "voice.wav"

#### Scenario: Piper engine ignores refWavPath
- **WHEN** `start()` is called with `config: PiperEngineConfig(...)` (no refWavPath field exists on Piper config)
- **THEN** voice cloning is not used, since `PiperEngineConfig` does not carry a `refWavPath` field at all

### Requirement: TtsIsolate opens the engine the message names
The TtsIsolate SHALL accept a `TtsEngineType` parameter in `LoadModelMessage`. When engineType is `irodori`, the isolate SHALL create and use the Irodori-TTS engine on speech.cpp. When engineType is `piper`, the isolate SHALL create and use `PiperTtsEngine`. The `LoadModelMessage` SHALL also accept an optional `dicDir` parameter for piper's OpenJTalk dictionary path, and optional synthesis parameters (lengthScale, noiseScale, noiseW). The `LoadModelMessage` SHALL carry the session abort handle address (`abortHandleAddress`), which the worker gives to the Irodori-TTS engine so the abort flag is checked during synthesis; `ModelLoadedResponse` SHALL NOT carry a synthesis context pointer. The worker Isolate SHALL call `resetAbort()` before each synthesis to ensure the abort flag is clear.

#### Scenario: Load irodori engine in isolate
- **WHEN** a `LoadModelMessage` with engineType=irodori is sent to the isolate
- **THEN** the isolate creates the Irodori-TTS engine, loads the model with the session abort handle, and responds with `ModelLoadedResponse(success: true)`

#### Scenario: Load piper engine in isolate
- **WHEN** a `LoadModelMessage` with engineType=piper and dicDir="models/piper/open_jtalk_dic" is sent
- **THEN** the isolate creates a `PiperTtsEngine`, loads the model, and responds with `ModelLoadedResponse(success: true)` (piper does not check the abort flag)

#### Scenario: Synthesis with piper returns compatible result
- **WHEN** a `SynthesizeMessage` is sent to an isolate running PiperTtsEngine
- **THEN** the isolate responds with `SynthesisResultResponse` containing Float32List audio and sampleRate, same format as irodori

#### Scenario: Reset abort before each synthesis
- **WHEN** a `SynthesizeMessage` is received by the worker Isolate running the irodori engine
- **THEN** `resetAbort()` is called on the engine before starting synthesis

## MODIFIED Requirements

### Requirement: Graceful stop with data preservation
The system SHALL support stopping the streaming pipeline at any time. Stopping SHALL first call `abort()` on the TtsIsolate to interrupt any in-progress synthesis via the session abort handle, then wait for the synthesis to terminate, then dispose the TTS Isolate via the normal `DisposeMessage` flow to ensure the loaded model is freed and GPU memory is released. Stopping SHALL halt both playback and generation, update the episode status to "partial" if generation was incomplete, clean up the TTS Isolate, and clean up temporary playback files. Generated segments SHALL be preserved in the database.

#### Scenario: Stop during streaming playback
- **WHEN** the user stops the streaming controller while segment 5 of 15 is playing and segments 0-7 have been generated
- **THEN** playback stops, generation stops, the episode status is set to "partial", the TTS Isolate is disposed, and segments 0-7 remain in the database

#### Scenario: Stop during active synthesis releases GPU memory
- **WHEN** the user stops the streaming controller while synthesis is actively running on the worker Isolate
- **THEN** abort() is called first to interrupt synthesis, the Isolate's event loop becomes responsive, DisposeMessage is processed, the loaded model is freed, and GPU memory is released

#### Scenario: Stop when all segments already generated
- **WHEN** the user stops the streaming controller and all segments have been generated (status "completed")
- **THEN** playback stops but the episode status remains "completed"

#### Scenario: Highlight and state cleared on stop
- **WHEN** the streaming controller is stopped
- **THEN** `TtsPlaybackState` is set to `stopped`, `TtsHighlightRange` is set to null, and temporary files are cleaned up

## REMOVED Requirements

### Requirement: Unified streaming start
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Single entry point for streaming start」が引き継ぐ。

### Requirement: TtsIsolate engine type dispatch
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「TtsIsolate opens the engine the message names」が引き継ぐ。
