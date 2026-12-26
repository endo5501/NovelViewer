## Purpose

Stored-audio TTS playback pipeline: sentence-level text segmentation (with ruby stripping), background-Isolate audio generation, Riverpod state machine (none/generating/ready × stopped/playing/paused), playback start position from selection, in-text TTS highlight, auto page turn, and Windows-specific just_audio_media_kit initialization.
## Requirements
### Requirement: Text segmentation for TTS
The system SHALL split novel text into sentence-level segments for TTS processing. Segmentation SHALL occur at full-width sentence-ending punctuation (`。`, `！`, `？`), at half-width sentence-ending punctuation (`.`, `!`, `?`), and at newline characters. A half-width sentence-ending punctuation mark SHALL be treated as a sentence boundary only when, after skipping any run of immediately-following closing brackets, the next character is a whitespace character or the end of the text; otherwise it SHALL NOT trigger a split (so decimals such as `3.14`, mid-word periods, and an opening quote that directly follows a period such as `A."Bcd` are preserved). When a closing bracket (`」`, `』`, `）`, `"`, `)`) immediately follows sentence-ending punctuation, the split SHALL occur after the closing bracket. Empty segments SHALL be excluded. Ruby HTML tags SHALL be stripped to plain text (base text only) before segmentation. The Ruby tag stripping pattern SHALL handle all common Ruby HTML formats including those with `<rb>` tags and optional `<rp>` tags, and SHALL use the same regex pattern as `parseRubyText` to ensure consistent offset calculation. Each segment SHALL track its start offset and length relative to the stripped text. When a segment is created by splitting at a newline, the offset SHALL account for any leading whitespace that is trimmed: the offset SHALL point to the first non-whitespace character, and the length SHALL equal the trimmed text length.

#### Scenario: Split text at sentence-ending punctuation
- **WHEN** text "今日は天気です。明日も晴れるでしょう。" is segmented
- **THEN** two segments are produced: "今日は天気です。" (offset 0, length 8) and "明日も晴れるでしょう。" (offset 8, length 11)

#### Scenario: Split at closing bracket after punctuation
- **WHEN** text "「走れ！」彼は叫んだ。" is segmented
- **THEN** two segments are produced: "「走れ！」" and "彼は叫んだ。"

#### Scenario: Split at newlines
- **WHEN** text "第一章\n物語の始まり。" is segmented
- **THEN** two segments are produced: "第一章" and "物語の始まり。"

#### Scenario: Skip empty segments
- **WHEN** text contains consecutive newlines like "前文。\n\n後文。"
- **THEN** empty segments between newlines are excluded, producing "前文。" and "後文。"

#### Scenario: Strip ruby tags before segmentation
- **WHEN** text contains ruby tags like "<ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>を読む。"
- **THEN** segmentation operates on plain text "漢字を読む。" and produces one segment

#### Scenario: Strip ruby tags with rb element
- **WHEN** text contains ruby tags with rb element like "<ruby><rb>漢字</rb><rt>かんじ</rt></ruby>を読む。"
- **THEN** segmentation operates on plain text "漢字を読む。" and produces one segment with the same offset as the parseRubyText-based display

#### Scenario: Ruby tag pattern matches parseRubyText pattern
- **WHEN** text contains any Ruby HTML tag format
- **THEN** the TextSegmenter's ruby stripping SHALL produce the same plain text as concatenating all PlainTextSegment.text and RubyTextSegment.base from parseRubyText output

#### Scenario: Trim adjusts offset for leading whitespace at newline split
- **WHEN** text "テスト。\n　第二章\n次の行。" is segmented and "　第二章" is split at a newline
- **THEN** the segment text is "第二章" with offset pointing to the position of "第" (after the full-width space), not the position of "　"

#### Scenario: Split English text at half-width period followed by space
- **WHEN** text "Hello world. Goodbye world." is segmented
- **THEN** two segments are produced: "Hello world." and "Goodbye world."

#### Scenario: Split English text at question mark and exclamation mark
- **WHEN** text "Who are you? Run away! Now." is segmented
- **THEN** three segments are produced: "Who are you?", "Run away!", and "Now."

#### Scenario: Do not split at a decimal point
- **WHEN** text "The value is 3.14 today." is segmented
- **THEN** one segment is produced: "The value is 3.14 today." (the period in `3.14` is not a boundary because it is followed by a digit)

#### Scenario: Split dialogue at a period before a closing quote
- **WHEN** text "He said \"OK.\" She replied." is segmented
- **THEN** two segments are produced: "He said \"OK.\"" and "She replied." (the closing quote after the period is absorbed into the first segment)

#### Scenario: Do not split when a closing bracket is followed by a word
- **WHEN** text "A.\"Bcd and more text follows here." is segmented
- **THEN** one segment is produced, because after skipping the closing quote the next character is a letter (not whitespace), so the period is not treated as a boundary and the opening quote is not absorbed into a previous sentence

### Requirement: TTS audio generation in Isolate
The system SHALL perform TTS audio generation in a separate Dart Isolate to avoid blocking the UI thread. The Isolate SHALL load the TTS model, accept synthesis requests, and return generated audio data to the main Isolate. The Isolate SHALL support graceful shutdown that ensures native TTS engine resources are properly released before the Isolate terminates.

#### Scenario: Generate audio in background Isolate
- **WHEN** a sentence is submitted for TTS generation
- **THEN** the audio is generated in a separate Isolate and the main Isolate receives the resulting audio data (Float32List) without UI freeze

#### Scenario: Load model in Isolate
- **WHEN** TTS playback is initiated for the first time
- **THEN** the TTS model is loaded within the Isolate using the configured model directory path

#### Scenario: Handle generation failure in Isolate
- **WHEN** TTS generation fails in the Isolate (e.g., invalid text, model error)
- **THEN** the main Isolate receives an error message and playback is stopped gracefully

#### Scenario: Graceful Isolate shutdown
- **WHEN** `dispose()` is called on the TTS Isolate
- **THEN** a dispose message is sent to the Isolate, the Isolate releases native TTS engine resources, and the Isolate terminates naturally before the method returns

#### Scenario: Graceful shutdown with timeout
- **WHEN** `dispose()` is called and the Isolate does not terminate within 2 seconds
- **THEN** the Isolate is forcefully killed to prevent indefinite blocking

#### Scenario: Dispose during active synthesis
- **WHEN** `dispose()` is called while the Isolate is processing a synthesis request
- **THEN** the dispose message is queued after the current synthesis completes, native resources are released, and the Isolate terminates without crashing

### Requirement: TTS playback state management
The system SHALL expose TTS state via Riverpod providers. The state SHALL include: audio generation state (none, generating, ready), playback status (stopped, playing, paused), generation progress (current segment index, total count), the currently highlighted text range, and error information.

#### Scenario: Initial state is none/stopped
- **WHEN** the application starts
- **THEN** the TTS audio state is "none", the playback state is "stopped", and no highlight range is set

#### Scenario: State transitions to generating
- **WHEN** the user presses the "読み上げ音声生成" button
- **THEN** the TTS audio state changes to "generating" with progress 0/N

#### Scenario: State transitions to ready on generation complete
- **WHEN** all segments have been generated and saved
- **THEN** the TTS audio state changes to "ready"

#### Scenario: State transitions to playing on play
- **WHEN** the user presses play with stored audio available
- **THEN** the playback state changes to "playing" and the highlight range is set

#### Scenario: State transitions to paused
- **WHEN** the user presses pause during playback
- **THEN** the playback state changes to "paused" and the highlight range remains set

#### Scenario: State transitions to stopped on stop
- **WHEN** playback is stopped (by user action or end of segments)
- **THEN** the playback state changes to "stopped" and the highlight range is cleared

#### Scenario: State returns to none on delete
- **WHEN** the user deletes stored audio
- **THEN** the TTS audio state changes to "none"

### Requirement: Playback start position
The system SHALL determine the playback start position from the first of these that applies: the current text selection, unless playback has already started from it; the stopped sentence, when it starts within the visible text; the visible text. The selection SHALL be tracked as both the selected text and the selection's start offset expressed in **plain-text coordinates** — the coordinate space of the text after ruby markup has been replaced by its base text, which is the same space used by `TtsSegment.offset`, `tts_segments.text_offset`, and the TTS highlight range. The system SHALL NOT reconstruct the offset by searching the selected text within the raw file content.

When a selection offset is available, playback SHALL begin from the segment with the largest `offset` <= the selection offset, resolved against the segment list produced by segmenting the current text. Segments that have no stored audio SHALL be eligible as the start position; the resolution SHALL NOT be restricted to segments already present in the database. If no segment satisfies the condition, playback SHALL begin from segment 0.

When the visible text determines the position, playback SHALL begin from the first segment that starts within the visible text. If no segment starts there, playback SHALL begin from the segment with the largest `offset` <= the offset of the first visible position, or from segment 0 if there is none. In vertical mode the visible text is the current page; in horizontal mode it is the text of the lines in the viewport, not counting a line more than half hidden at its edge. These rules apply to playback the user starts; moving on to another episode SHALL still begin from its first segment.

#### Scenario: Start from selected text position
- **WHEN** the user has selected text whose plain-text start offset is 50 and presses play
- **THEN** playback begins from the segment whose offset is the largest value <= 50

#### Scenario: Start position is unaffected by ruby markup
- **WHEN** the text contains ruby markup such as `<ruby>魔法<rp>《</rp><rt>まほう</rt><rp>》</rp></ruby>` before the selected position, and the user selects a sentence and presses play
- **THEN** playback begins from the selected sentence, not from a later sentence shifted by the length of the ruby markup

#### Scenario: Start from a selection that contains ruby
- **WHEN** the user selects a range that includes a ruby-annotated word and presses play
- **THEN** playback begins from the segment containing the start of that selection, not from segment 0

#### Scenario: Start from a segment that has not been generated
- **WHEN** the episode is in "partial" status with only segments 0-9 stored in the database, and the user selects a position inside segment 60 and presses play
- **THEN** playback begins from segment 60, generating its audio on demand, rather than from segment 9

#### Scenario: Start from the visible text when no selection
- **WHEN** no text is selected, no stopped sentence is visible, and the user presses play in the middle of the episode
- **THEN** playback begins from the first sentence that starts within the visible text

#### Scenario: Start from beginning when no selection
- **WHEN** no text is selected, no stopped sentence is remembered, the beginning of the episode is displayed, and the user presses play
- **THEN** playback begins from segment 0

#### Scenario: Page begins in the middle of a sentence
- **WHEN** the current vertical page begins with the rest of a sentence from the previous page, and the user presses play
- **THEN** playback begins from the next sentence, which starts on the current page, and the view does not turn back

#### Scenario: One sentence fills the visible text
- **WHEN** no sentence starts within the visible text and the user presses play
- **THEN** playback begins from the sentence that covers the first visible position

#### Scenario: Start from a restored reading position
- **WHEN** the app is restarted, an episode is opened at its saved reading position, and the user presses play
- **THEN** playback begins from the first sentence that starts within the visible text

#### Scenario: Repeated text does not misresolve the start position
- **WHEN** the user selects an occurrence of a short string that also appears earlier in the same episode and presses play
- **THEN** playback begins from the segment containing the selected occurrence, not from the segment containing the first occurrence in the text

### Requirement: Resume from the stopped sentence
The system SHALL remember, while the app runs, the sentence at which the latest playback ended before reaching the end of its episode. When no unused selection exists and that sentence starts within the visible text, playback SHALL begin from that sentence. Only one such sentence SHALL be remembered, and it SHALL NOT be persisted.

#### Scenario: Stop and play again
- **WHEN** the user stops playback during a sentence in the middle of the page and presses play again without moving the view
- **THEN** playback begins from the beginning of that sentence, not from the top of the page

#### Scenario: Stopped while the next sentence is being generated
- **WHEN** the user stops playback after a sentence finished and before the next one sounds, and presses play again
- **THEN** playback begins from the sentence that sounded last

#### Scenario: Stopped before anything sounded
- **WHEN** the user starts playback, stops it before any sentence sounds, and presses play again without moving the view
- **THEN** playback begins from the same sentence as the first time

#### Scenario: View moved away from the stopped sentence
- **WHEN** the user stops playback, moves to a page or scroll position where the stopped sentence does not start, and presses play
- **THEN** playback begins from the visible text, not from the stopped sentence

#### Scenario: Stopped after moving to another episode
- **WHEN** playback moved on to the next episode, and the user stops it there and presses play again
- **THEN** playback begins from the sentence stopped at in that next episode

#### Scenario: Returned to the beginning while paused
- **WHEN** the user returns to the beginning of the episode while paused, stops, and presses play again
- **THEN** the view has moved to the beginning, and playback begins from the first sentence

#### Scenario: File renamed by a download
- **WHEN** a download renames the file of the open episode without changing its text after playback was stopped, and the user presses play
- **THEN** playback begins from the stopped sentence

### Requirement: Forgetting the stopped sentence
The system SHALL forget the stopped sentence when a different episode is opened, when the text of the episode is no longer the text that was played, and when playback reaches the end of the episode.

#### Scenario: Another episode opened in between
- **WHEN** the user stops playback, opens another episode, returns to the first one, and presses play
- **THEN** playback begins from the visible text

#### Scenario: Text changed
- **WHEN** the episode's text is replaced after playback was stopped, and the user presses play
- **THEN** playback begins from the visible text

#### Scenario: Played to the end
- **WHEN** playback reaches the end of the episode and the user presses play without moving the view
- **THEN** playback begins from the first sentence starting within the visible text

### Requirement: A selection starts playback once
A selection that playback has started from SHALL NOT determine the start position again. Making a selection anew, even of the same range, SHALL make it usable again. The selection SHALL remain displayed and available to other features.

#### Scenario: Selection left over after a stop
- **WHEN** the user starts playback from a selection, stops it several sentences later with the selection still present, and presses play
- **THEN** playback begins from the stopped sentence, not from the selection

#### Scenario: Same range selected again
- **WHEN** the user clears a used selection, selects the same range again, and presses play
- **THEN** playback begins from the selection

#### Scenario: Search after playback
- **WHEN** a selection has been used to start playback and the user presses the search shortcut
- **THEN** the search uses the selected text

### Requirement: Playback stop conditions
The system SHALL stop TTS playback when the user presses the stop button or navigates to a different episode. Page navigation within the same episode (arrow keys, swipe, mouse wheel) SHALL NOT stop playback.

#### Scenario: Stop playback via stop button
- **WHEN** the user presses the stop button during TTS playback
- **THEN** audio playback stops and the highlight is cleared

#### Scenario: Stop playback on episode change
- **WHEN** the user selects a different episode during TTS playback
- **THEN** playback stops and the highlight is cleared

#### Scenario: Continue playback on page navigation within episode
- **WHEN** the user presses an arrow key during TTS playback in vertical mode
- **THEN** playback continues (auto page turn handles navigation)

### Requirement: TTS text highlight
The system SHALL highlight the currently playing sentence during TTS playback. The highlight SHALL use a visually distinct color (green with 0.3 opacity) that differs from search highlights (yellow) and selection highlights (blue). The highlight SHALL be applied in both horizontal and vertical display modes. The highlight SHALL be cleared when playback stops.

#### Scenario: Highlight current sentence during playback
- **WHEN** a sentence is being played by TTS
- **THEN** all characters of that sentence are displayed with a semi-transparent green background

#### Scenario: Highlight moves to next sentence
- **WHEN** the current sentence finishes playing and the next sentence begins
- **THEN** the highlight moves from the previous sentence to the new sentence

#### Scenario: Search highlight takes precedence over TTS highlight
- **WHEN** a character is both within the TTS highlight range and matches the active search query
- **THEN** the character is displayed with the search highlight color (yellow)

#### Scenario: Clear highlight when playback stops
- **WHEN** TTS playback is stopped (by user or end of text)
- **THEN** the TTS highlight is removed from all characters

### Requirement: Auto page turn during TTS playback
The system SHALL automatically navigate to the page or scroll position containing the currently playing sentence. In vertical display mode, the system SHALL navigate to the page containing the highlighted text. In horizontal display mode, the system SHALL scroll to make the highlighted text visible, computing the position from the actual rendered layout, including wrapped lines and ruby annotations. The auto page turn SHALL be stable: once the viewer navigates to the correct page, it SHALL NOT immediately revert to a previous page due to widget rebuilds triggered by TTS state changes. The text viewer panel SHALL memoize the parsed segment list so that the same list reference is reused when the underlying text content has not changed, preventing unnecessary widget updates that could reset page state.

#### Scenario: Auto page turn in vertical mode
- **WHEN** the TTS highlight moves to a sentence on the next page in vertical display mode
- **THEN** the viewer automatically navigates to that page

#### Scenario: Auto scroll in horizontal mode
- **WHEN** the TTS highlight moves to a sentence below the current scroll position in horizontal display mode
- **THEN** the viewer automatically scrolls to make the sentence visible

#### Scenario: No page turn when sentence is already visible
- **WHEN** the TTS highlight moves to the next sentence on the same page
- **THEN** no page navigation occurs

#### Scenario: Page does not flicker back after TTS auto page turn
- **WHEN** the TTS highlight causes an auto page turn from page 1 to page 2 in vertical mode
- **THEN** the viewer SHALL remain on page 2 and SHALL NOT momentarily revert to page 1

#### Scenario: Segment list is memoized across TTS state changes
- **WHEN** the TTS highlight range changes (triggering a TextViewerPanel rebuild)
- **THEN** the parsed segment list passed to VerticalTextViewer SHALL be the same object reference if the underlying text content has not changed

#### Scenario: Auto page turn works for page 2 and beyond
- **WHEN** the TTS highlight moves to a sentence on page 3 in vertical display mode
- **THEN** the viewer navigates to page 3, and the TTS highlight is correctly displayed on that page

#### Scenario: Auto scroll with wrapped lines
- **WHEN** the TTS highlight moves in horizontal display mode to a sentence preceded by paragraphs that wrap to several visual lines
- **THEN** the line on which the sentence starts is within the viewport

#### Scenario: Auto scroll with ruby
- **WHEN** the TTS highlight moves in horizontal display mode to a sentence preceded by ruby annotations
- **THEN** the line on which the sentence starts is within the viewport

#### Scenario: Auto scroll with larger system text
- **WHEN** the operating system's text size is larger than the default and the TTS highlight moves in horizontal display mode
- **THEN** the line on which the sentence starts is within the viewport

#### Scenario: Auto scroll within a long paragraph
- **WHEN** the TTS highlight moves in horizontal display mode to a sentence in the same paragraph that starts below the viewport
- **THEN** the viewer scrolls so that the line on which the sentence starts is within the viewport

### Requirement: Windows audio platform initialization
The system SHALL initialize the `just_audio_media_kit` platform implementation on Windows to enable audio playback via the `just_audio` API. Initialization SHALL occur in `main()` after `WidgetsFlutterBinding.ensureInitialized()` and before any audio playback is attempted. The initialization SHALL only be performed on Windows (`Platform.isWindows`). macOS SHALL continue to use `just_audio`'s built-in platform support without `just_audio_media_kit`.

#### Scenario: Audio playback works on Windows
- **WHEN** TTS generates a WAV file and `JustAudioPlayer` calls `setFilePath()` and `play()` on Windows
- **THEN** the audio is played back through the speakers using the media_kit backend

#### Scenario: Initialization runs only on Windows
- **WHEN** the app starts on Windows
- **THEN** `JustAudioMediaKit.ensureInitialized()` is called with `windows: true`

#### Scenario: macOS playback is unaffected
- **WHEN** the app starts on macOS
- **THEN** `JustAudioMediaKit.ensureInitialized()` is NOT called, and audio playback uses `just_audio`'s built-in macOS support

### Requirement: Windows audio dependencies
The system SHALL include `just_audio_media_kit` and `media_kit_libs_windows_audio` as dependencies in `pubspec.yaml` to provide Windows-compatible audio decoding and playback for `just_audio`.

#### Scenario: Dependencies are declared in pubspec.yaml
- **WHEN** `pubspec.yaml` is inspected
- **THEN** `just_audio_media_kit` and `media_kit_libs_windows_audio` are listed as dependencies

### Requirement: Keyboard toggle control for playback
システムは、キーボードショートカット（既定Ctrl+T）による単一のトグル操作でTTSの再生を制御しなければならない（SHALL）。ショートカットはフォーカスを持たないTTSコントロールへ届くよう、要求プロバイダ（command bus、既存の停止要求プロバイダと同一パターン）を介して伝達されなければならない（SHALL）。TTSコントロールはトグル要求を受け取ったとき、現在の `(TtsAudioState × TtsPlaybackState)` に応じて次のように解決しなければならない（SHALL）: 停止中（再生していない）→ 生成/再生を開始、再生中（playing/waiting）→ 一時停止、一時停止中（paused）→ 再開。

#### Scenario: トグルで再生を開始する
- **WHEN** 再生していない状態でTTSトグルショートカット（既定Ctrl+T）が押される
- **THEN** 選択中のファイルに対してTTSの生成/再生が開始される

#### Scenario: トグルで一時停止する
- **WHEN** 再生中（playing）の状態でTTSトグルショートカットが押される
- **THEN** 再生が一時停止される

#### Scenario: トグルで再開する
- **WHEN** 一時停止中（paused）の状態でTTSトグルショートカットが押される
- **THEN** 再生が再開される

#### Scenario: トグル要求はcommand bus経由で伝達される
- **WHEN** フォーカスがTTSコントロール以外（ビューアやファイルブラウザ）にある状態でTTSトグルショートカットが押される
- **THEN** トグル要求が要求プロバイダを通じてTTSコントロールへ伝達され、再生状態が切り替わる

#### Scenario: モデル未設定時は何もしない
- **WHEN** TTSモデルが未設定（コントロールが非表示）の状態でTTSトグルショートカットが押される
- **THEN** 再生は開始されず、エラーも発生しない

#### Scenario: トグルに停止は含まれない
- **WHEN** TTSトグルショートカット（Ctrl+T）が押される
- **THEN** 解決される動作は開始/一時停止/再開のいずれかであり、停止（stop）は含まれない（停止はEscapeに集約される）

### Requirement: Stop playback via Escape key
システムは、Escapeキーによる文脈依存のキャンセル操作の一部としてTTS再生を停止できなければならない（SHALL）。Escapeの意味はフォーカス文脈によって分岐し、明示的な優先順位ロジックを持ってはならない（SHALL NOT）。検索入力フィールドにフォーカスがある場合、Escapeは検索のクローズに使われTTSは停止しない（SHALL NOT）。検索入力フィールド以外（テキストビューア等）にフォーカスがある場合で、かつTTSが再生中（playing/waiting）または一時停止中（paused）であれば、EscapeはTTS再生を停止しなければならない（SHALL）。停止対象のTTS状態が無ければ、Escapeは何も行ってはならない（SHALL NOT）。Escapeは固定のキャンセルキーであり、カスタマイズ対象の論理アクションに含めてはならない（SHALL NOT）。

#### Scenario: Escapeで再生を停止する
- **WHEN** フォーカスがテキストビューアにあり、TTSが再生中の状態でEscapeを押す
- **THEN** TTS再生が停止する

#### Scenario: Escapeで一時停止中の再生を停止する
- **WHEN** フォーカスがテキストビューアにあり、TTSが一時停止中の状態でEscapeを押す
- **THEN** TTS再生が停止する

#### Scenario: 検索入力中のEscapeはTTSを停止しない
- **WHEN** 検索入力フィールドにフォーカスがある状態（かつTTSが再生中）でEscapeを押す
- **THEN** 検索が閉じられ、TTSは停止しない

#### Scenario: 対象状態が無いときは何もしない
- **WHEN** フォーカスがテキストビューアにあり、TTSが再生していない状態でEscapeを押す
- **THEN** 何も起きない

