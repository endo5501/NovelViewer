## Purpose

Drive incremental TTS synthesis and playback for an episode, persisting generated segments and surfacing observable failures during cleanup.
## Requirements
### Requirement: Unified streaming start
The system SHALL provide a single entry point `TtsStreamingController.start()` that automatically determines the appropriate mode based on existing data. If no episode exists, it SHALL start fresh generation with immediate playback. If an episode exists with matching text_hash, it SHALL begin playing segments using existing audio where available and generating audio on-demand for segments without audio_data. The controller SHALL accept text, fileName, an optional `startOffset`, an optional `resolveRefWavPath` callback, an optional `dictionaryRepository`, and a required `TtsEngineConfig` (typed; either `Qwen3EngineConfig` or `PiperEngineConfig`). All engine-specific parameters (modelDir, sampleRate, languageId, refWavPath, dicDir, synthesis parameters) SHALL be carried by the `TtsEngineConfig` rather than as separate `start()` parameters. The `resolveRefWavPath` callback SHALL be used to resolve per-segment ref_wav_path filenames from the database to absolute filesystem paths before passing them to the TTS engine. When a `dictionaryRepository` is provided, the system SHALL apply dictionary substitution to each segment's text when writing new segment records to `tts_segments.text`.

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

#### Scenario: Start with qwen3 engine config
- **WHEN** `start()` is called with `config: Qwen3EngineConfig(refWavPath: "voice.wav", languageId: 2058, ...)`
- **THEN** the TtsIsolate loads TtsEngine (qwen3) with voice cloning support

#### Scenario: Piper engine ignores refWavPath
- **WHEN** `start()` is called with `config: PiperEngineConfig(...)` (no refWavPath field exists on Piper config)
- **THEN** voice cloning is not used, since `PiperEngineConfig` does not carry a `refWavPath` field at all

### Requirement: TtsIsolate engine type dispatch
The TtsIsolate SHALL accept a `TtsEngineType` parameter in `LoadModelMessage`. When engineType is `qwen3`, the isolate SHALL create and use `TtsEngine` (existing behavior). When engineType is `piper`, the isolate SHALL create and use `PiperTtsEngine`. The `LoadModelMessage` SHALL also accept an optional `dicDir` parameter for piper's OpenJTalk dictionary path, and optional synthesis parameters (lengthScale, noiseScale, noiseW). The `LoadModelMessage` SHALL carry the session abort handle address (`abortHandleAddress`), which the worker wires into `qwen3_tts_init` for qwen3 models so the abort flag is checked during synthesis; `ModelLoadedResponse` SHALL NOT carry a synthesis context pointer. The worker Isolate SHALL call `resetAbort()` before each synthesis to ensure the abort flag is clear.

#### Scenario: Load qwen3 engine in isolate
- **WHEN** a `LoadModelMessage` with engineType=qwen3 is sent to the isolate
- **THEN** the isolate creates a `TtsEngine`, initializes the model with the session abort handle, and responds with `ModelLoadedResponse(success: true)`

#### Scenario: Load piper engine in isolate
- **WHEN** a `LoadModelMessage` with engineType=piper and dicDir="models/piper/open_jtalk_dic" is sent
- **THEN** the isolate creates a `PiperTtsEngine`, loads the model, and responds with `ModelLoadedResponse(success: true)` (piper does not check the abort flag)

#### Scenario: Synthesis with piper returns compatible result
- **WHEN** a `SynthesizeMessage` is sent to an isolate running PiperTtsEngine
- **THEN** the isolate responds with `SynthesisResultResponse` containing Float32List audio and sampleRate, same format as qwen3

#### Scenario: Reset abort before each synthesis
- **WHEN** a `SynthesizeMessage` is received by the worker Isolate running qwen3 engine
- **THEN** `resetAbort()` is called on the engine before starting synthesis

### Requirement: Text hash validation
The system SHALL compute a SHA-256 hash of the episode text and store it in the `text_hash` column of the `tts_episodes` table. On each `start()` call, the system SHALL compare the current text hash with the stored hash. If they differ, the existing episode and all segments SHALL be deleted and generation SHALL restart from scratch.

#### Scenario: Text unchanged since last generation
- **WHEN** `start()` is called and the text hash matches the stored episode's text_hash
- **THEN** the existing episode data is reused

#### Scenario: Text changed since last generation
- **WHEN** `start()` is called and the text hash differs from the stored episode's text_hash
- **THEN** the existing episode and all segments are deleted, and a new episode is created with the updated text_hash

#### Scenario: Text hash stored on new episode creation
- **WHEN** a new episode is created during `start()`
- **THEN** the SHA-256 hash of the full text content is stored in the episode's text_hash column

### Requirement: Audio buffer drain between segments
The streaming pipeline SHALL delegate per-segment playback (including buffer drain handling and `pause`-not-`stop` semantics) to a shared `SegmentPlayer` component. The `SegmentPlayer` SHALL wait for the audio output device to finish draining its buffer after each segment's playback completes, including the last segment, before proceeding. The wait duration SHALL be configurable via the `SegmentPlayer.bufferDrainDelay` constructor parameter (default 500ms, suitable for Windows WASAPI). For intermediate segments, after the buffer drain delay, the `SegmentPlayer` SHALL call `pause()` on the audio player. For the last segment, `pause()` is not required. The system SHALL NOT call `stop()` between segments, as `stop()` destroys the underlying platform player. If the user stops playback during the buffer drain delay, the delay SHALL be skipped and stop SHALL proceed immediately.

#### Scenario: Buffer drain delay prevents audio cutoff
- **WHEN** segment N finishes playback (completed state is received) and segment N+1 is ready
- **THEN** the `SegmentPlayer` waits for the configured buffer drain delay before loading segment N+1

#### Scenario: pause() resets playing flag after buffer drain
- **WHEN** the buffer drain delay completes after segment N and segment N is not the last segment
- **THEN** the `SegmentPlayer` calls `pause()` on the audio player, resetting the internal `playing` flag to `false`

#### Scenario: Last segment waits for buffer drain before cleanup
- **WHEN** the last segment finishes playback (completed state is received)
- **THEN** the `SegmentPlayer` waits for the configured buffer drain delay before disposing the audio player

#### Scenario: stop() is not called between segments
- **WHEN** segment N completes and the system transitions to segment N+1
- **THEN** the `SegmentPlayer` SHALL NOT call `stop()` on the audio player between segments

#### Scenario: Buffer drain delay is zero in tests
- **WHEN** the controller is constructed with a `SegmentPlayer` whose `bufferDrainDelay: Duration.zero` (or constructed via the convenience `bufferDrainDelay:` constructor parameter that propagates to the segment player)
- **THEN** no delay occurs between segments, allowing tests to complete quickly

#### Scenario: Buffer drain skipped on stop
- **WHEN** the user stops playback while the buffer drain delay is pending
- **THEN** the delay is skipped and stop proceeds immediately

### Requirement: TtsSession ownership of model-load and synthesis lifecycle
`TtsStreamingController` SHALL delegate model-load (`ensureModelLoaded`) and synthesis (`synthesize`) orchestration to a shared `TtsSession` component. The controller SHALL NOT maintain its own `_subscription`, `_modelLoaded` flag, or `_activeSynthesisCompleter` state — these SHALL live in `TtsSession` exclusively. The controller SHALL hold a single `TtsSession` instance for its lifetime and dispose it as part of `dispose()`.

#### Scenario: ensureModelLoaded is delegated
- **WHEN** the controller needs to ensure the TTS engine model is loaded with a given `TtsEngineConfig`
- **THEN** the controller calls `_session.ensureModelLoaded(config)` and the session manages the underlying isolate communication and the `_modelLoaded` flag

#### Scenario: synthesize is delegated
- **WHEN** the controller initiates synthesis for a segment
- **THEN** the controller calls `_session.synthesize(...)` and the session manages the active completer and abort wiring

#### Scenario: abort is delegated and idempotent
- **WHEN** the controller stops the pipeline while synthesis is in-flight
- **THEN** the controller calls `_session.abort()` exactly once; subsequent calls during the same abort cycle are no-ops

#### Scenario: dispose releases session resources
- **WHEN** the controller is disposed
- **THEN** `_session.dispose()` is called and the session's stream subscription, completer, and any pending isolate handles are released

### Requirement: Producer-consumer pipeline coordination
The system SHALL run generation and playback concurrently using a producer-consumer pattern. The generation loop (producer) SHALL synthesize segments sequentially and notify readiness after each segment is stored. The playback loop (consumer) SHALL play segments in order, loading from the database. When the playback loop reaches a segment that has not yet been generated and has no stored audio_data, it SHALL wait for the generation notification before proceeding. When the playback loop reaches a segment that already has audio_data in the database (from prior generation or edit screen regeneration), it SHALL play that segment immediately without waiting for the generation loop. After each segment's playback completes, the system SHALL wait for the audio buffer drain delay and call `pause()` before loading the next segment.

#### Scenario: Playback proceeds while generation continues
- **WHEN** segment 0 has been generated and is playing, and segment 1 is being generated
- **THEN** playback of segment 0 continues uninterrupted while generation of segment 1 proceeds in parallel

#### Scenario: Next segment ready before current playback ends
- **WHEN** segment 1 has been generated and stored, and segment 0 is still playing
- **THEN** after segment 0 completes, the system waits for the buffer drain delay, calls `pause()`, and then begins segment 1 playback

#### Scenario: Playback catches up to generation
- **WHEN** segment 2 playback completes and segment 3 has not yet been generated and has no stored audio_data
- **THEN** the playback loop waits for the buffer drain delay, calls `pause()`, then waits for segment 3 generation to complete before playing it

#### Scenario: First segment triggers playback start
- **WHEN** the first segment (or first segment from startOffset) is generated and stored during fresh generation
- **THEN** playback begins immediately without waiting for subsequent segments

#### Scenario: Segment with pre-existing audio skips generation wait
- **WHEN** the playback loop reaches segment 5 which already has audio_data stored from a prior edit screen regeneration
- **THEN** the segment plays immediately from stored audio without waiting for the generation loop

#### Scenario: All segments play without audio cutoff
- **WHEN** 4 segments are played continuously using a BehaviorSubject-backed player state stream
- **THEN** all 4 segments SHALL be played to completion without any segment being skipped due to stale `completed` state replay

### Requirement: Waiting state display
The system SHALL set `TtsPlaybackState` to `waiting` when the playback loop is waiting for the generation loop to produce the next segment. The UI SHALL display a loading indicator while in this state. The highlight of the previously played segment SHALL be maintained during the waiting state.

#### Scenario: Waiting state activated when playback catches up
- **WHEN** the current segment finishes playing and the next segment has not been generated yet
- **THEN** `TtsPlaybackState` changes to `waiting` and a loading indicator is shown

#### Scenario: Waiting state deactivated when segment ready
- **WHEN** the next segment becomes available while in `waiting` state
- **THEN** `TtsPlaybackState` changes to `playing` and the segment begins playback

#### Scenario: Highlight preserved during waiting
- **WHEN** the system is in `waiting` state after playing segment N
- **THEN** the highlight range from segment N remains visible on the text viewer

### Requirement: Graceful stop with data preservation
The system SHALL support stopping the streaming pipeline at any time. Stopping SHALL first call `abort()` on the TtsIsolate to interrupt any in-progress synthesis via the shared context pointer, then wait for the synthesis to terminate, then dispose the TTS Isolate via the normal `DisposeMessage` flow to ensure `qwen3_tts_free` is called and GPU memory is released. Stopping SHALL halt both playback and generation, update the episode status to "partial" if generation was incomplete, clean up the TTS Isolate, and clean up temporary playback files. Generated segments SHALL be preserved in the database.

#### Scenario: Stop during streaming playback
- **WHEN** the user stops the streaming controller while segment 5 of 15 is playing and segments 0-7 have been generated
- **THEN** playback stops, generation stops, the episode status is set to "partial", the TTS Isolate is disposed, and segments 0-7 remain in the database

#### Scenario: Stop during active synthesis releases GPU memory
- **WHEN** the user stops the streaming controller while synthesis is actively running on the worker Isolate
- **THEN** abort() is called first to interrupt synthesis, the Isolate's event loop becomes responsive, DisposeMessage is processed, qwen3_tts_free is called, and GPU memory is released

#### Scenario: Stop when all segments already generated
- **WHEN** the user stops the streaming controller and all segments have been generated (status "completed")
- **THEN** playback stops but the episode status remains "completed"

#### Scenario: Highlight and state cleared on stop
- **WHEN** the streaming controller is stopped
- **THEN** `TtsPlaybackState` is set to `stopped`, `TtsHighlightRange` is set to null, and temporary files are cleaned up

### Requirement: Pause and resume streaming playback
The system SHALL support pausing and resuming during streaming playback. Pause SHALL stop audio playback at the current position. Generation SHALL continue during pause. Resume SHALL restart audio from the paused position.

#### Scenario: Pause during playback
- **WHEN** the user pauses while segment 3 is playing
- **THEN** audio pauses at the current position, `TtsPlaybackState` changes to `paused`, and generation continues in the background

#### Scenario: Resume from pause
- **WHEN** the user resumes from a paused state
- **THEN** audio resumes from the paused position and `TtsPlaybackState` changes to `playing`

### Requirement: Streaming stops on episode navigation
The system SHALL stop the streaming pipeline when the user navigates to a different episode. Generated segments SHALL be preserved with the episode status set to "partial" if generation was incomplete.

#### Scenario: Navigate away during streaming
- **WHEN** the user selects a different episode while the streaming pipeline is active
- **THEN** the pipeline stops, generated segments are preserved, and the episode status is updated appropriately

### Requirement: Ruby text used for TTS synthesis
The system SHALL use ruby text (furigana from `<rt>` elements) instead of base text when preparing text segments for TTS synthesis. When the text segmenter strips ruby HTML tags, it SHALL replace each `<ruby>` block with the content of its `<rt>` element rather than the base text. This ensures that the TTS engine receives the author-intended pronunciation. Additionally, the text segmenter SHALL apply length-based splitting (as defined by the tts-text-length-guard capability) after sentence-ending splitting, ensuring that long sentences are further divided before TTS synthesis.

#### Scenario: Ruby text extracted for single ruby tag
- **WHEN** the text contains `<ruby>一軒家<rt>いっけんや</rt></ruby>`
- **THEN** the text segmenter produces "いっけんや" as the text for that portion

#### Scenario: Ruby text extracted for multiple ruby tags
- **WHEN** the text contains `<ruby>魔法<rt>まほう</rt></ruby>の<ruby>杖<rt>つえ</rt></ruby>`
- **THEN** the text segmenter produces "まほうのつえ" as the text for that portion

#### Scenario: Ruby text extracted with rp elements present
- **WHEN** the text contains `<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>`
- **THEN** the text segmenter produces "かんじ" as the text for that portion

#### Scenario: Ruby text extracted with rb elements present
- **WHEN** the text contains `<ruby><rb>八百万</rb><rp>（</rp><rt>やおよろず</rt><rp>）</rp></ruby>`
- **THEN** the text segmenter produces "やおよろず" as the text for that portion

#### Scenario: Mixed plain and ruby text segmented correctly
- **WHEN** the text contains `これは<ruby>漢字<rt>かんじ</rt></ruby>です。`
- **THEN** the text segmenter produces "これはかんじです。" as the full segment text

#### Scenario: Text hash changes trigger regeneration
- **WHEN** a previously generated episode's text is re-segmented with ruby text extraction
- **THEN** the text hash differs from the stored hash and the existing audio is automatically regenerated

#### Scenario: Long sentence without punctuation is split by length
- **WHEN** the text segmenter processes a 250-character sentence with no sentence-ending punctuation but a comma at position 180
- **THEN** the sentence is split into two segments at the comma position

### Requirement: Stop cleanup errors are observable
When the streaming controller's `stop()` cleanup path encounters an exception while releasing audio resources, the system SHALL log the exception at WARNING level via `Logger('tts.streaming')` rather than swallowing it silently. The cleanup SHALL still complete its state-clearing finally block (so `TtsPlaybackState` reaches `stopped` and `TtsHighlightRange` is set to `null` per existing requirements). If the same path encounters multiple errors, each is logged separately.

#### Scenario: Cleanup error is logged
- **WHEN** the streaming controller calls `stop()` and one of the resource-release operations (e.g., audio player tear-down) throws
- **THEN** a WARNING-level `LogRecord` is emitted on `Logger('tts.streaming')` carrying the exception, the state-clearing finally block still runs, and `TtsPlaybackState` ends in `stopped`

#### Scenario: Successful cleanup does not log
- **WHEN** the streaming controller calls `stop()` and all resources release cleanly
- **THEN** no cleanup warning is emitted (only the existing INFO/FINE diagnostics, if any)

### Requirement: TtsStreamingController accepts a Reader function for provider access
The `TtsStreamingController` constructor SHALL accept a `Reader` (typedef: `T Function<T>(ProviderListenable<T>)`) for accessing Riverpod state, rather than requiring a `ProviderContainer` instance. Call sites SHALL pass `ref.read` (or an equivalent reader) so the controller does not depend on `ProviderScope.containerOf(BuildContext)`. The controller's lifetime SHALL be permitted to outlive any single `WidgetRef` because the `Reader` function delegates to the underlying long-lived `ProviderContainer` internally.

#### Scenario: Controller is constructed with ref.read
- **WHEN** `TtsStreamingController` is instantiated by `TtsControlsBar`
- **THEN** the constructor receives `read: ref.read` and the controller stores the `Reader` for later use without holding a reference to a `ProviderContainer`

#### Scenario: Controller reads providers via the injected reader
- **WHEN** the controller needs to read `TtsSession`, `TtsEngineConfig`, or other provider values during `start()`/`stop()`/`abort()`
- **THEN** it invokes the injected `Reader` function (`_read(someProvider)`) rather than calling `ProviderScope.containerOf` or holding a stored `ProviderContainer`

#### Scenario: No ProviderScope.containerOf at the call site
- **WHEN** the source of `TtsControlsBar` (or any other call site that constructs `TtsStreamingController`) is inspected
- **THEN** no `ProviderScope.containerOf(context)` invocation appears for the purpose of constructing the controller

#### Scenario: Tests inject a custom reader
- **WHEN** a unit test constructs `TtsStreamingController` with a fake `Reader` returning fixture values
- **THEN** the controller operates against those fixture values without requiring a Riverpod `ProviderContainer` to be constructed in the test setup

### Requirement: Synthesis failure is surfaced and never masquerades as completed

The streaming pipeline SHALL distinguish a genuine synthesis/model-load failure from a user-initiated stop and from normal completion. Within the generation/playback loop, when `ensureModelLoaded` returns `false` or `synthesize` returns `null` while `_stopped` is `false`, the system SHALL treat this as a failure (not a stop). On `start()` completion the system SHALL set the episode status as follows: if the run was stopped by the user, the status SHALL be `partial`; if the run failed and at least one stored segment has audio data, the status SHALL be `partial`; if the run failed and no stored segment has audio data, the system SHALL delete the episode record so that the file's derived `TtsAudioState` reverts to `none`; if the run finished normally, the status SHALL be `completed` only when every segment of the text has stored audio, and `partial` otherwise. A run that began at a `startOffset` past segment 0 covers only that suffix, so the segments before the start position remain ungenerated and the episode SHALL NOT be reported as `completed`. The system SHALL NOT mark an episode `completed` when a failure occurred. The `start()` method SHALL return a `TtsStartOutcome` value (`completed`, `stopped`, or `failed`) describing the result so callers can react to failures; `completed` describes the run finishing without failure or stop and is independent of the persisted episode status. A failure that kept some audio and a failure with no audio both return `failed` (the difference is reflected in the persisted episode status, not the outcome).

The system MUST rely on `_stopped` being set before `abort()` during `stop()`, which guarantees that any `false`/`null` returned because of an abort is observed with `_stopped` already `true`; therefore a `false`/`null` observed while `_stopped` is `false` is always a real engine failure.

#### Scenario: Model-load failure with no audio deletes the episode
- **WHEN** `start()` is called, no prior audio exists, and `ensureModelLoaded` returns `false` while the user has not stopped
- **THEN** no segment is marked, the episode record is deleted, the derived `TtsAudioState` for the file becomes `none`, and `start()` returns `failed`

#### Scenario: Mid-stream synthesis failure with partial audio yields partial
- **WHEN** `start()` generates and stores audio for the first 2 of 5 segments, then `synthesize` returns `null` for segment 2 while the user has not stopped
- **THEN** the episode status is set to `partial`, the 2 stored segments are preserved, and `start()` returns `failed`

#### Scenario: User stop is not treated as a failure
- **WHEN** the user stops the pipeline mid-generation so that `_stopped` is `true` before the in-flight `synthesize` completes with `null`
- **THEN** the episode status is set to `partial`, no episode is deleted, and `start()` returns `stopped` (not `failed`)

#### Scenario: Successful run completes normally
- **WHEN** `start()` generates audio for all segments without any failure or stop
- **THEN** the episode status is set to `completed` and `start()` returns `completed`

#### Scenario: Run started past a gap stays partial
- **WHEN** `start()` is called with a `startOffset` resolving to segment 4 of 5, segments 2 and 3 have no stored audio, and the run reaches the end without failure or stop
- **THEN** the episode status is set to `partial` (not `completed`) so the file browser does not show it as fully generated and an MP3 export does not silently omit the ungenerated segments, while `start()` still returns `completed`

### Requirement: Failure is reported to the user via a localized notification

When `TtsStreamingController.start()` returns `failed`, the calling UI (`TtsControlsBar._startStreaming`) SHALL display a localized snackbar informing the user that audio generation failed. The notification SHALL use a localized message key present in all supported locales (`ja`, `en`, `zh`). When `start()` returns any value other than `failed` (including `stopped`), no failure snackbar SHALL be shown.

失敗の原因文言が得られる場合、通知はローカライズされた見出しに続けてその原因文言を提示 SHALL する。原因文言はネイティブ層が動的に生成する文字列であり、翻訳対象と SHALL NOT。原因文言が得られない場合、通知は見出しのみを提示 SHALL する。

`TtsStreamingController` SHALL 失敗判定を行う時点で `TtsSession` から失敗理由を取得し、`start()` の呼び出し元が参照できる形で保持する。`TtsSession` は `start()` の終了処理で dispose されるため、呼び出し元が dispose 後のセッションへ問い合わせることに依存 SHALL NOT。`TtsStartOutcome` の列挙値は変更 SHALL NOT。

通知は共通の失敗通知経路を通して表示 SHALL する。すなわち、ユーザーが閉じるまで残り、詳細アクションを備える。呼び出し元は見出しを headline、原因文言を cause とする `FailureReport` を構築 SHALL する。合成失敗は例外ではなく `TtsStartOutcome` として戻るため、スタックトレースは省略 SHALL する。

診断情報には、失敗時刻、アプリケーションバージョン、TTSエンジン種別、モデル名、対象ファイル名を含める SHALL。

#### Scenario: Failure shows a localized snackbar
- **WHEN** `_startStreaming` awaits `start()` and the returned outcome is `failed`
- **THEN** a snackbar with the localized "audio generation failed" message is shown via `ScaffoldMessenger`

#### Scenario: Stop does not show a failure snackbar
- **WHEN** `_startStreaming` awaits `start()` and the returned outcome is `stopped`
- **THEN** no failure snackbar is shown

#### Scenario: Localization parity
- **WHEN** the failure message key is resolved
- **THEN** a non-empty translation exists in `app_ja.arb`, `app_en.arb`, and `app_zh.arb`

#### Scenario: Failure with a native cause appends the cause
- **WHEN** 合成が "unsupported WAV encoding (need PCM16, PCM24, or float32)" で失敗し `start()` が `failed` を返す
- **THEN** スナックバーにローカライズされた見出しと "unsupported WAV encoding (need PCM16, PCM24, or float32)" の両方を含むメッセージが表示される

#### Scenario: Failure without a cause shows the headline only
- **WHEN** `start()` が `failed` を返し、コントローラが保持する失敗理由が `null` である
- **THEN** スナックバーにローカライズされた見出しのみが表示される

#### Scenario: Failure reason survives session disposal
- **WHEN** `start()` が失敗して戻り、その終了処理で `TtsSession` が dispose されている
- **THEN** 呼び出し元は `TtsStreamingController` から失敗理由を取得できる

#### Scenario: The failure notification persists and offers details
- **WHEN** `start()` が `failed` を返して失敗スナックバーが表示される
- **THEN** スナックバーは既定の表示時間が経過しても表示されたままであり、詳細アクションを備える

#### Scenario: The report carries the synthesis diagnostics
- **WHEN** 合成が失敗し、詳細ダイアログを開いてコピーする
- **THEN** コピーされたテキストに失敗時刻、アプリケーションバージョン、TTSエンジン種別、モデル名、対象ファイル名が含まれる

#### Scenario: No stack trace section appears
- **WHEN** 合成失敗の詳細ダイアログをコピーする
- **THEN** スタックトレースの節は出力に現れない

### Requirement: Native engine error messages are logged

`TtsSession` SHALL log the native error string carried by isolate responses at WARNING level via its `Logger` rather than discarding it. In `ensureModelLoaded`, when the received `ModelLoadedResponse` has a non-null `error`, the session SHALL emit a WARNING log carrying that error before resolving the load result. In `synthesize`, when the received `SynthesisResultResponse` has a non-null `error` (or null audio), the session SHALL emit a WARNING log carrying the error before completing the synthesis result with `null`. Logging SHALL NOT change the existing return contract (`ensureModelLoaded` still returns `bool`, `synthesize` still returns the response or `null`).

加えて、`TtsSession` SHALL 直近の合成失敗の原因文言を保持し、`synthesize` が `null` を返した呼び出し元がそれを取得できるようにする。保持される値は次のとおりとする。

- `SynthesisResultResponse` が非 null の `error` を伴って失敗した場合、その `error` 文字列
- ワーカー死亡により合成が完了しなかった場合、その死亡理由の文字列
- 原因文言が得られない失敗（audio が null で `error` も null）の場合、`null`

`synthesize` が成功した場合、保持されている原因文言 SHALL クリアされる。この保持は既存の戻り値契約を変更 SHALL NOT（`synthesize` は引き続きレスポンスまたは `null` を返す）。

#### Scenario: Model-load error is logged
- **WHEN** `ensureModelLoaded` receives a `ModelLoadedResponse(success: false, error: "model file not found")`
- **THEN** a WARNING-level `LogRecord` carrying "model file not found" is emitted on the session's logger and `ensureModelLoaded` returns `false`

#### Scenario: Synthesis error is logged
- **WHEN** `synthesize` receives a `SynthesisResultResponse(error: "vocab load failed", audio: null)`
- **THEN** a WARNING-level `LogRecord` carrying "vocab load failed" is emitted on the session's logger and `synthesize` completes with `null`

#### Scenario: Successful responses do not log a warning
- **WHEN** `ensureModelLoaded` receives `ModelLoadedResponse(success: true)` and `synthesize` receives a response with audio and no error
- **THEN** no WARNING-level error log is emitted by the session for those responses

#### Scenario: Synthesis error is retained for the caller
- **WHEN** `synthesize` receives a `SynthesisResultResponse(error: "unsupported WAV encoding (need PCM16, PCM24, or float32)", audio: null)`
- **THEN** `synthesize` completes with `null` かつ セッションが保持する直近の失敗理由が "unsupported WAV encoding (need PCM16, PCM24, or float32)" を含む

#### Scenario: Worker death reason is retained for the caller
- **WHEN** `synthesize` の待機中にワーカーが死亡し `WorkerDiedResponse(error: "isolate crashed")` を受信する
- **THEN** `synthesize` completes with `null` かつ セッションが保持する直近の失敗理由が "isolate crashed" を含む

#### Scenario: Successful synthesis clears the retained reason
- **WHEN** 直前の `synthesize` が失敗して理由が保持されている状態で、次の `synthesize` が音声を伴うレスポンスで成功する
- **THEN** セッションが保持する直近の失敗理由は `null` になる

### Requirement: Skipped segments are neither played nor generated

During the streaming playback loop, the system SHALL treat a segment whose stored record has `skip = 1` as absent: it SHALL NOT be synthesized, SHALL NOT be played, and SHALL NOT update the text highlight range. The loop SHALL proceed to the next segment.

This check SHALL be independent of `audio_data`. A skipped segment MAY retain stored audio (marking a segment as skipped does not delete it), so the presence of `audio_data` SHALL NOT cause it to be played.

Skipped segments SHALL NOT be counted in the number of segments remaining to generate, so the generation progress indicator reflects only the work that will actually be performed.

#### Scenario: Skipped segment without audio is not generated
- **WHEN** playback reaches a segment whose record has `skip = 1` and `audio_data = NULL`
- **THEN** no synthesis is requested and playback moves to the next segment

#### Scenario: Skipped segment holding audio is not played
- **WHEN** playback reaches a segment whose record has `skip = 1` and non-NULL `audio_data`
- **THEN** the stored audio is not played and playback moves to the next segment

#### Scenario: Skipped segments are excluded from the generation total
- **WHEN** `start()` is called for an episode with 15 segments where 3 have `skip = 1` and no audio, and the remaining 12 have no audio
- **THEN** the reported generation total is 12

#### Scenario: Skipping does not disturb the highlight of neighbouring segments
- **WHEN** segment 4 is skipped and playback moves from segment 3 to segment 5
- **THEN** the highlight range moves directly from segment 3's range to segment 5's range without an intermediate update for segment 4

### Requirement: Blank synthesis input is recorded as skipped instead of synthesized

Before requesting synthesis for a segment, the system SHALL check whether the text to be synthesized is blank (empty after trimming whitespace). When it is blank, the system SHALL NOT call the TTS engine. Instead it SHALL persist a segment record with `skip = 1`, `audio_data = NULL`, and `sample_count = NULL`, then continue with the next segment. This SHALL NOT be reported as a synthesis failure and SHALL NOT stop playback.

Reason: a line consisting only of symbols (e.g. `――‐`) becomes its own segment. Once a no-reading dictionary entry is applied its text becomes empty, and passing an empty string to the engine fails. Because a synthesis failure aborts the run, a single such line would otherwise stop generation and playback for the rest of the episode.

#### Scenario: A dictionary-emptied segment is skipped during streaming
- **WHEN** `start()` reaches a segment with no stored record whose text becomes empty after dictionary substitution
- **THEN** the TTS engine is not called, a record with `skip = 1` and NULL audio is inserted, and playback continues with the next segment

#### Scenario: Blank input does not surface a failure notification
- **WHEN** a segment's synthesis input is blank
- **THEN** no synthesis failure notification is shown and the playback result is not marked as failed

#### Scenario: A whitespace-only stored text is skipped
- **WHEN** playback reaches a segment whose stored text consists only of whitespace and which has no audio
- **THEN** the engine is not called and the segment is recorded as skipped

### Requirement: Episode completion counts skipped segments as satisfied

When the streaming controller updates the episode status after a run, it SHALL treat a segment as satisfied if it holds audio **or** is marked as skipped. The episode SHALL be marked `completed` when the number of satisfied segments reaches the number of segments produced by segmenting the episode text.

Reason: skipped segments never acquire audio by design. Counting only segments with `audio_data` would leave any episode containing a skip permanently `partial`, and the file browser's completion indicator would never appear for it.

#### Scenario: Episode with skipped segments reaches completed
- **WHEN** a run finishes for a 15-segment episode where 12 segments hold audio and 3 are marked as skipped
- **THEN** the episode status is set to `completed`

#### Scenario: Episode with a remaining ungenerated segment stays partial
- **WHEN** a run is stopped for a 15-segment episode where 11 segments hold audio, 3 are skipped, and 1 is neither
- **THEN** the episode status is set to `partial`

### Requirement: A failed run keeps the episode only when real audio exists

When a run ends in failure, the system SHALL decide between preserving the episode as `partial` and deleting it by counting segments that hold audio — skipped segments SHALL NOT count towards that decision, even though they count as satisfied for completion.

Reason: an episode whose only rows are skipped holds nothing playable or exportable. Preserving it would show a "partially generated" indicator for a file with no audio in it — the very state the delete branch exists to prevent.

#### Scenario: A failure leaving only skipped rows deletes the episode
- **WHEN** a run records a blank segment as skipped, then fails synthesizing the next segment, leaving no segment with audio
- **THEN** the episode is deleted and the file reverts to having no TTS audio

#### Scenario: A failure with some real audio preserves the episode
- **WHEN** a run generates audio for one segment, records another as skipped, then fails
- **THEN** the episode is preserved with status `partial`

### Requirement: A model-load failure carries its reason to the notification
モデルの読み込みに失敗した場合も、その理由（ワーカー isolate が返したエラー文言）を、合成失敗と同じく失敗通知の原因文言として提示 SHALL する。`TtsSession` は直近のモデル読み込み失敗の理由を保持 SHALL し、`TtsStreamingController` は読み込み失敗で `failed` を返すとき、その理由を失敗理由として保持 SHALL する。理由が得られない場合（中断による読み込み終了など）は、従来どおり見出しのみを提示する。

ネイティブライブラリが無い、モデルファイルが壊れているといった読み込み失敗は、理由が無ければ「生成に失敗しました」としか伝わらず、原因を突き止められない。iOS では、Piper のライブラリを同梱し忘れたビルドで、この状況が起こりうる。

#### Scenario: A load failure shows the reason
- **WHEN** ワーカー isolate がモデル読み込みに失敗して "Piper native library piper_plus.framework is not in this build" を返し、`start()` が `failed` を返す
- **THEN** 失敗スナックバーに、ローカライズされた見出しとその文言の両方が表示される

#### Scenario: An aborted load shows no reason
- **WHEN** 停止操作による中断でモデル読み込みが終わる
- **THEN** `start()` は `failed` を返さず、失敗スナックバーは表示されない

#### Scenario: The load reason does not leak into a later run
- **WHEN** 読み込みに失敗した後、別の実行でモデル読み込みに成功し、合成が理由なしで失敗する
- **THEN** その失敗の通知に、以前の読み込み失敗の理由は表示されない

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
