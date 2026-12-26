# Spec Delta

## ADDED Requirements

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

## MODIFIED Requirements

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
