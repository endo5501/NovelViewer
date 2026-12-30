## Purpose

Vertical (top-to-bottom, right-to-left) text rendering using a Wrap-based layout: per-character fixed-width centering, vertical character map, kinsoku (push-out) line breaking, dynamic page-based pagination via measured font metrics, navigation (arrow keys, swipe, mouse wheel), search highlighting, and TTS highlight offset mapping.

## Requirements

### Requirement: Vertical text rendering
The system SHALL render text content in vertical writing mode (top-to-bottom, right-to-left columns) using a Wrap widget with vertical axis direction and RTL text direction. Each character SHALL be rendered individually as a separate widget within the Wrap layout. Each character widget SHALL be wrapped in a fixed-width container (`SizedBox`) with width equal to the current font size, and the character SHALL be horizontally centered within that container using a `Center` widget. This ensures consistent column alignment regardless of platform-specific font metrics differences. Characters SHALL be rendered with compact vertical spacing by setting the TextStyle `height` property to approximately 1.1 and minimizing the Wrap `spacing` to avoid excessive gaps between characters. The Wrap widget's `runSpacing` SHALL use the column spacing value from the settings (default `8.0`) instead of a hardcoded constant. The `VerticalTextPage` SHALL accept a `columnSpacing` parameter to control the `runSpacing` value. The Wrap widget SHALL be wrapped in a GestureDetector to support text selection via drag gestures. The `VerticalTextPage` SHALL accept an `onSelectionChanged` callback. Each character widget SHALL be assigned a `GlobalKey` to enable post-layout collection of actual rendered rectangles for accurate hit testing.

The Wrap SHALL be positioned at the top-right of the area given to `VerticalTextPage` by an `Align` placed INSIDE the `GestureDetector`, so that the `GestureDetector` occupies the full incoming constraints while the text itself keeps its top-right placement. `VerticalTextViewer` SHALL NOT wrap `VerticalTextPage` in an `Align` of its own, because that would shrink the page's render box back to the size of the rendered text.

#### Scenario: Text is displayed vertically
- **WHEN** the display mode is set to vertical
- **THEN** characters are arranged from top to bottom within each column, and columns flow from right to left

#### Scenario: Line breaks create new columns
- **WHEN** the text content contains newline characters in vertical mode
- **THEN** a new column starts at the position of each newline, with subsequent text continuing from the top of the new column

#### Scenario: Empty line creates a visible empty column
- **WHEN** the text content contains consecutive newline characters (blank line) in vertical mode
- **THEN** an empty column SHALL be rendered with the same width as a text column (one character width), creating visible space between adjacent text columns

#### Scenario: Column overflow wraps to next column
- **WHEN** a column of text exceeds the available vertical height
- **THEN** the remaining characters wrap to a new column to the left

#### Scenario: GestureDetector wraps the vertical text layout
- **WHEN** the vertical text page is rendered
- **THEN** a GestureDetector is present as a parent of the Wrap widget to capture pan gestures for text selection

#### Scenario: The page render box fills the area it is given
- **WHEN** a page whose text occupies only part of the available width is rendered (for example the last page of a file)
- **THEN** the `VerticalTextPage` render box SHALL still cover the full area given to it, while the rendered text SHALL remain aligned to the top-right of that area

#### Scenario: Characters are horizontally centered in fixed-width containers
- **WHEN** any character is rendered in vertical text mode
- **THEN** the character SHALL be placed inside a SizedBox with width equal to the current font size, and the character SHALL be horizontally centered within that SizedBox

#### Scenario: Column alignment is consistent across platforms
- **WHEN** vertical text is rendered on different platforms (macOS, Windows)
- **THEN** characters within each column SHALL be aligned vertically in a straight line regardless of individual character width differences in the platform's font

#### Scenario: Ruby base and annotation characters use fixed-width containers
- **WHEN** ruby text (base and annotation) is rendered in vertical mode
- **THEN** each base character SHALL be wrapped in a SizedBox with width equal to the base font size, and each ruby annotation character SHALL be wrapped in a SizedBox with width equal to the ruby font size, both horizontally centered

#### Scenario: Column spacing uses configurable value
- **WHEN** the vertical text page is rendered with a `columnSpacing` parameter
- **THEN** the Wrap widget's `runSpacing` SHALL be set to the provided `columnSpacing` value

#### Scenario: Default column spacing
- **WHEN** the vertical text page is rendered without an explicit `columnSpacing` parameter
- **THEN** the Wrap widget's `runSpacing` SHALL use the default value of `8.0`

### Requirement: Vertical character mapping
The system SHALL replace horizontal-specific characters with their vertical writing equivalents when rendering in vertical mode. The mapping SHALL cover the full set defined in the Qiita reference article's VerticalRotated class, plus NovelViewer-specific additions. Colons (`:`, `：`) and semicolons (`;`, `；`) SHALL NOT be part of this substitution map; they are handled by physical rotation as defined in the "Vertical punctuation rotation" requirement.

#### Scenario: Punctuation is mapped to vertical form
- **WHEN** punctuation characters `。`, `、`, `,`, `､` are encountered in vertical mode
- **THEN** they are rendered as `︒`, `︑`, `︐`, `︑` respectively

#### Scenario: Long vowel marks and dashes are mapped to vertical bar
- **WHEN** any of `ー`, `ｰ`, `-`, `_`, `−`, `－`, `─`, `—` are encountered in vertical mode
- **THEN** they are rendered as `丨` (CJK unified ideograph U+4E28)

#### Scenario: Wave dashes are mapped to vertical form
- **WHEN** `〜` or `～` are encountered in vertical mode
- **THEN** they are rendered as `丨`

#### Scenario: Arrows are rotated 90 degrees
- **WHEN** arrow characters `↑`, `↓`, `←`, `→` are encountered in vertical mode
- **THEN** they are rendered as `→`, `←`, `↑`, `↓` respectively (rotated 90° clockwise)

#### Scenario: Brackets are mapped to vertical forms
- **WHEN** bracket characters are encountered in vertical mode
- **THEN** they are mapped as follows:
  - Corner brackets: `「」｢｣` → `﹁﹂`, `『』` → `﹃﹄`
  - Parentheses: `（）()` → `︵︶`
  - Square brackets: `［］[]` → `﹇﹈`
  - Curly brackets: `｛｝{}` → `︷︸`
  - Lenticular brackets: `【】` → `︻︼`, `〖〗` → `︗︘`
  - Angle brackets: `＜＞<>` → `︿﹀`, `〈〉` → `︿﹀`, `《》` → `︽︾`
  - Tortoise shell brackets: `〔〕` → `︹︺`

#### Scenario: Colons and semicolons are rotated, not substituted
- **WHEN** `：`, `:`, `；`, or `;` are encountered in vertical mode
- **THEN** they are NOT substituted via `verticalCharMap`, and are instead rendered by physical 90° clockwise rotation as defined in the "Vertical punctuation rotation" requirement

#### Scenario: Equals signs are mapped to vertical form
- **WHEN** `＝` or `=` are encountered in vertical mode
- **THEN** they are rendered as `॥`

#### Scenario: Ellipsis and two-dot leader are mapped to vertical form
- **WHEN** `…` or `‥` are encountered in vertical mode
- **THEN** they are rendered as `︙` or `︰` respectively

#### Scenario: Slash is mapped to vertical form
- **WHEN** `／` is encountered in vertical mode
- **THEN** it is rendered as `＼`

#### Scenario: Space is mapped to ideographic space
- **WHEN** a half-width space `' '` is encountered in vertical mode
- **THEN** it is rendered as a full-width ideographic space `'　'`

#### Scenario: Unmapped characters remain unchanged
- **WHEN** a character without a vertical mapping is encountered in vertical mode
- **THEN** the character is rendered as-is without transformation

### Requirement: Vertical punctuation rotation

The system SHALL render a defined set of horizontal-specific punctuation characters by physically rotating the glyph 90° clockwise (using `Transform.rotate` with an angle of π/2 radians) when rendering in vertical mode, instead of substituting them with Unicode vertical presentation forms. The rotation SHALL be a paint-only transform that does NOT change the character cell's layout dimensions: the rotated cell SHALL occupy the same width and height as a non-rotated character cell, so the vertical column rhythm, pagination (`charsPerColumn`), highlight backgrounds, mark sidebars, and hit-test rectangles remain consistent. (`RotatedBox` SHALL NOT be used, because it swaps the child's width and height during layout and would shrink the cell height for narrow punctuation.) The original character SHALL be preserved (no character substitution), so that character count and text offsets remain unchanged for search and TTS highlight mapping. The set of rotation-target characters SHALL be defined in the data layer (`vertical_char_map.dart`) alongside the existing character map, and a helper SHALL determine whether a given character belongs to the rotation set. Rotation-target characters SHALL NOT have entries in `verticalCharMap` (they SHALL bypass `mapToVerticalChar`). Both the main vertical text renderer and the ruby renderer SHALL apply this rotation consistently.

The rotation-target characters SHALL be:
- Double quotes: `"` (U+0022), `＂` (U+FF02), `"` (U+201C), `"` (U+201D)
- Single quotes / apostrophes: `'` (U+0027), `＇` (U+FF07), `'` (U+2018), `'` (U+2019)
- Backticks: `` ` `` (U+0060), `｀` (U+FF40)
- Colons: `:` (U+003A), `：` (U+FF1A)
- Semicolons: `;` (U+003B), `；` (U+FF1B)

#### Scenario: Double quotes are rotated 90 degrees clockwise
- **WHEN** any of `"`, `＂`, `"`, `"` are encountered in vertical mode
- **THEN** the original character is rendered rotated 90° clockwise via `Transform.rotate` (angle π/2) within its fixed-size cell whose dimensions match a non-rotated character cell, and the character is NOT substituted

#### Scenario: Single quotes and apostrophes are rotated 90 degrees clockwise
- **WHEN** any of `'`, `＇`, `'`, `'` are encountered in vertical mode
- **THEN** the original character is rendered rotated 90° clockwise via `Transform.rotate` (angle π/2) within its fixed-size cell whose dimensions match a non-rotated character cell, and the character is NOT substituted

#### Scenario: Backticks are rotated 90 degrees clockwise
- **WHEN** `` ` `` or `｀` are encountered in vertical mode
- **THEN** the original character is rendered rotated 90° clockwise via `Transform.rotate` (angle π/2) within its fixed-size cell whose dimensions match a non-rotated character cell, and the character is NOT substituted

#### Scenario: Colons and semicolons are rotated 90 degrees clockwise
- **WHEN** any of `:`, `：`, `;`, `；` are encountered in vertical mode
- **THEN** the original character is rendered rotated 90° clockwise via `Transform.rotate` (angle π/2) within its fixed-size cell whose dimensions match a non-rotated character cell, so the colon's dots appear side by side, and the character is NOT substituted

#### Scenario: Rotation preserves the original character
- **WHEN** a rotation-target character is rendered in vertical mode
- **THEN** the underlying character value is unchanged (no substitution occurs), so character count and text offsets used for search and TTS highlight mapping are identical to the source text

#### Scenario: Rotation preserves the character cell dimensions
- **WHEN** a rotation-target character and a non-rotated character are rendered in the same vertical text with the same font size
- **THEN** the rotation-target character's cell SHALL have the same height as the non-rotated character's cell, so the vertical column rhythm is not shrunk by the rotation

#### Scenario: Rotation applies in ruby rendering
- **WHEN** a rotation-target character appears as a ruby base character or ruby annotation character in vertical mode
- **THEN** the character is rendered with the same 90° clockwise rotation as in the main vertical text renderer

### Requirement: Kinsoku processing for column splitting
The system SHALL apply Japanese line-breaking rules (禁則処理) when splitting text into vertical columns. Line-head forbidden characters (行頭禁則文字) SHALL NOT appear as the first character of a column. Line-end forbidden characters (行末禁則文字) SHALL NOT appear as the last character of a column. The system SHALL use the "push-out" (追い出し) method to resolve violations: when a line-head forbidden character would appear at the start of a new column, the last character of the current column SHALL be moved to the start of the next column (making the current column one character shorter), so the forbidden character becomes the second character of the next column rather than the first. When a line-end forbidden character appears at the end of a column, it SHALL be moved to the start of the next column. All columns SHALL have at most `charsPerColumn` characters to ensure compatibility with the Wrap widget's vertical height constraint. Kinsoku character sets and判定 functions SHALL be defined in a separate data-layer module (`kinsoku.dart`) alongside other character-processing utilities.

Line-head forbidden characters (行頭禁則文字):
- Punctuation: `。、，．,.`
- Closing brackets: `）」』】〕｝〉》﹂﹄︶﹈︸﹀︼︺︘︾)]}`
- Middle dots and colons: `・：；`
- Exclamation and question marks: `！？!?`
- Long vowel mark: `ー`
- Leaders: `…‥`
- Small kana: `ぁぃぅぇぉっゃゅょゎァィゥェォッャュョヮヵヶ`

Line-end forbidden characters (行末禁則文字):
- Opening brackets: `（「『【〔｛〈《﹁﹃︵﹇︷︿︻︹︗︽([{`

RubyTextSegment SHALL be treated as an indivisible unit during kinsoku processing. The first base character of a RubyTextSegment SHALL be used for line-head forbidden character check, and the last base character SHALL be used for line-end forbidden character check.

A RubyTextSegment whose base text is empty SHALL be accepted without raising an exception. Such a segment SHALL contribute a character count of 0 to its column, and SHALL have no character available for the line-head or line-end forbidden character checks, so neither check SHALL be satisfied by it. Column splitting SHALL proceed as if the segment occupied no column space, while the segment itself SHALL still be emitted into the column so its ruby annotation remains visible.

Because such a segment carries no character, it SHALL NOT hide a neighbouring character from the forbidden character checks. The line-head check at a column boundary SHALL use the first character of the first entry at or after the boundary that has a character, and the line-end check SHALL use the last character of the last entry in the column that has a character. Consequently the characters of a line containing empty-base ruby segments SHALL be distributed across the columns that contain characters exactly as they are when those segments are removed. An empty-base ruby segment that falls on a column boundary MAY additionally occupy a column that contains no characters of its own; such a column carries only the ruby annotation.

#### Scenario: Line-head forbidden character triggers push-out of last column character
- **WHEN** a column split would place a line-head forbidden character (e.g., `。`, `、`, `）`, `」`) as the first character of a new column
- **THEN** the system SHALL move the last character of the current column to the start of the next column, making the current column one character shorter than `charsPerColumn`, so the forbidden character becomes the second character of the next column

#### Scenario: Line-end forbidden character is pushed to next column
- **WHEN** a column is filled to `charsPerColumn` and the last character is a line-end forbidden character (e.g., `（`, `「`, `『`)
- **THEN** the system SHALL move that character to the start of the next column, making the current column one character shorter than `charsPerColumn`

#### Scenario: Consecutive line-head forbidden characters are handled by push-out
- **WHEN** a column split would place multiple consecutive line-head forbidden characters (e.g., `。」` or `！？」`) at the start of a new column
- **THEN** the system SHALL push the last character of the current column to the next column, and the consecutive forbidden characters SHALL naturally follow as non-first characters in the next column

#### Scenario: No kinsoku violation at column boundary
- **WHEN** a column split occurs and neither the next character is line-head forbidden nor the last character is line-end forbidden
- **THEN** the column split SHALL occur at the standard `charsPerColumn` boundary without adjustment

#### Scenario: Kinsoku with RubyTextSegment
- **WHEN** a RubyTextSegment would begin a new column and the first base character of that segment is a line-head forbidden character
- **THEN** the last character of the current column SHALL be moved to the start of the next column, so the RubyTextSegment becomes the second entry of the next column

#### Scenario: First column is not affected by kinsoku
- **WHEN** the first character of the first column in a line is a line-head forbidden character
- **THEN** no adjustment SHALL be made because there is no previous column to push the character into

#### Scenario: Column at end of line is not affected by line-end kinsoku
- **WHEN** the last column of a line ends with a line-end forbidden character and no more text follows in the line
- **THEN** no adjustment SHALL be made because no subsequent column exists within the same line

#### Scenario: RubyTextSegment with empty base text does not raise
- **WHEN** a line containing a RubyTextSegment whose base text is empty (e.g. parsed from `<ruby><rb></rb><rp>(</rp><rt>戦術的優位性</rt><rp>)</rp></ruby>`) is split into columns
- **THEN** column splitting SHALL complete without raising an exception, and the empty-base segment SHALL be present in the resulting columns

#### Scenario: Empty-base RubyTextSegment consumes no column space
- **WHEN** a line contains exactly `charsPerColumn` plain characters plus one RubyTextSegment with empty base text
- **THEN** the resulting columns SHALL be split as if only the plain characters were present, because the empty-base segment contributes a character count of 0

#### Scenario: Empty-base RubyTextSegment at a column boundary is not subject to kinsoku
- **WHEN** an empty-base RubyTextSegment sits at a column boundary, either as the entry that would start the next column or as the last entry of the current column
- **THEN** neither the line-head nor the line-end forbidden character check SHALL be satisfied by that segment, and no push-out adjustment SHALL be triggered by it

#### Scenario: Empty-base RubyTextSegment does not hide a following line-head forbidden character
- **WHEN** one or more empty-base RubyTextSegments sit at a column boundary immediately before a line-head forbidden character
- **THEN** the line-head check SHALL read past those segments to that forbidden character, and the push-out SHALL be applied, so the forbidden character does not become the first character a reader sees in the new column

#### Scenario: Empty-base RubyTextSegments do not change how characters are distributed
- **WHEN** a line containing empty-base RubyTextSegments between characters is split into columns
- **THEN** the characters of the columns that contain characters SHALL be identical to the columns produced from the same line with those segments removed

#### Scenario: An empty-base RubyTextSegment on a column boundary may occupy its own column
- **WHEN** an empty-base RubyTextSegment immediately follows a column that has just been filled to `charsPerColumn`
- **THEN** the segment SHALL open a column that contains no characters, carrying only its ruby annotation, and the preceding characters SHALL keep their column assignment

### Requirement: Vertical text pagination
The system SHALL display vertical text in pages rather than as a scrollable area. Page boundaries SHALL be calculated dynamically based on both the available width and height of the display area. The pagination SHALL account for the fact that a single logical line (newline-separated text) may occupy multiple visual columns when its character count exceeds the available vertical height. Character dimensions (width and height) used for pagination calculations SHALL be measured from actual font metrics using TextPainter with a representative CJK character, rather than estimated from fontSize alone, to ensure pagination matches the Wrap widget's rendering across all font families and sizes. The maximum columns per page calculation SHALL account for the Wrap widget's runSpacing being applied on both sides of column-break sentinel widgets, resulting in an effective inter-column spacing of `2 * runSpacing` rather than `1 * runSpacing`. The `VerticalTextViewer` SHALL accept a `columnSpacing` parameter and use it in pagination calculations instead of a hardcoded constant. The vertical text display area SHALL be clipped to prevent any overflow from becoming visible beyond the display boundaries. Column character counts SHALL NOT exceed `charsPerColumn` but MAY be shorter (typically by 1 character) due to kinsoku push-out adjustments. The pagination SHALL compute a global text offset for each page based on the original text line structure. The per-page text offset SHALL count only actual text characters (PlainTextSegment.text.length and RubyTextSegment.base.length) and original newlines between lines, and SHALL NOT include synthetic newline separators inserted between wrapped columns of the same line. The computed per-page text offset SHALL be passed to each VerticalTextPage as a `pageStartTextOffset` property. When the VerticalTextViewer receives updated widget properties that do not change the segments list (reference equality), it SHALL NOT reset the current page number.

#### Scenario: Text is split into pages
- **WHEN** the text content exceeds the available display area in vertical mode
- **THEN** the text is divided into pages, each fitting within the display area without overflowing

#### Scenario: Long line spans multiple visual columns
- **WHEN** a single logical line contains more characters than can fit in the available vertical height
- **THEN** the pagination accounts for the multiple visual columns that line will occupy, preventing horizontal overflow

#### Scenario: Page boundary adjusts to window size
- **WHEN** the application window is resized while in vertical display mode
- **THEN** the page boundaries are recalculated to fit the new display area

#### Scenario: Current page indicator is displayed
- **WHEN** a paginated vertical text is displayed
- **THEN** the current page number and total page count are shown (e.g., "3 / 15")

#### Scenario: Pagination uses measured font metrics
- **WHEN** the pagination calculates column widths and characters per column
- **THEN** the character width and height are obtained by measuring a representative character ('あ') with the current TextStyle via TextPainter, not by estimating from fontSize

#### Scenario: Pagination remains accurate across font families
- **WHEN** the user switches between different font families (e.g., system default, Hiragino Mincho, YuGothic)
- **THEN** the pagination recalculates using the new font's actual metrics and text does not overflow the display area

#### Scenario: Pagination remains accurate across font sizes
- **WHEN** the user changes font size (anywhere in the 10.0-32.0 range)
- **THEN** the pagination recalculates using the actual rendered dimensions and text does not overflow the display area

#### Scenario: Column count accounts for sentinel runSpacing
- **WHEN** the pagination calculates the maximum number of columns per page
- **THEN** the calculation SHALL account for the double runSpacing caused by column-break sentinel widgets in the Wrap layout

#### Scenario: Display area is clipped to prevent overflow
- **WHEN** the vertical text page is rendered
- **THEN** the display area SHALL be clipped so that any content exceeding the boundaries is not visible to the user

#### Scenario: Empty columns from blank lines occupy full column width
- **WHEN** the text contains blank lines (paragraph separators) that produce empty columns
- **THEN** the pagination SHALL treat empty columns with the same width as non-empty columns (one character width), so that blank lines are visually represented as empty space between text columns
- **AND** the actual rendered width of all columns on a page SHALL be less than or equal to the available display width

#### Scenario: Page navigation with blank lines remains accurate
- **WHEN** the user navigates to a specific line number in text containing blank lines
- **THEN** the viewer SHALL correctly identify which page contains the target line, accounting for the columns per page

#### Scenario: Columns with kinsoku adjustment fit within page width
- **WHEN** the pagination groups columns into pages and some columns have variable character counts due to kinsoku processing
- **THEN** the pagination SHALL use the actual character count of each column for width calculation, ensuring columns fit within the available page width

#### Scenario: Pagination uses configurable column spacing
- **WHEN** the `VerticalTextViewer` is rendered with a `columnSpacing` parameter
- **THEN** the pagination calculation SHALL use the provided `columnSpacing` value instead of a hardcoded constant

#### Scenario: Column spacing change triggers re-pagination
- **WHEN** the column spacing setting is changed while vertical text is displayed
- **THEN** the pagination SHALL be recalculated with the new column spacing value and the display SHALL update accordingly

#### Scenario: Per-page text offset excludes synthetic newlines
- **WHEN** a single logical line wraps into 3 visual columns on page 1 with 2 synthetic newline separators
- **THEN** the text offset for page 2 SHALL equal the total text character count of page 1's original content (excluding the 2 synthetic newlines), not the page segment character count

#### Scenario: Per-page text offset is passed to VerticalTextPage
- **WHEN** a VerticalTextPage is rendered for page N
- **THEN** the page SHALL receive a `pageStartTextOffset` property equal to the sum of text characters on all preceding pages (excluding synthetic column-separator newlines)

#### Scenario: Page number is preserved across non-segment widget updates
- **WHEN** the VerticalTextViewer receives an update where only `ttsHighlightStart` or `ttsHighlightEnd` changed but the segments reference is identical
- **THEN** the current page number SHALL NOT be reset to 0

### Requirement: Arrow key page navigation
The system SHALL support left and right arrow key presses to navigate between pages in vertical display mode. The left arrow key SHALL advance to the next page and the right arrow key SHALL go to the previous page, matching the right-to-left reading direction of vertical Japanese text. Page transitions SHALL be accompanied by a slide animation as defined in the page-transition-animation capability.

#### Scenario: Left arrow advances to next page
- **WHEN** the user presses the left arrow key in vertical mode
- **THEN** the display advances to the next page with a slide animation (current page slides right, new page slides in from the left)

#### Scenario: Right arrow returns to previous page
- **WHEN** the user presses the right arrow key in vertical mode
- **THEN** the display returns to the previous page with a slide animation (current page slides left, new page slides in from the right)

#### Scenario: Left arrow on last page has no effect
- **WHEN** the user presses the left arrow key while on the last page
- **THEN** the display remains on the last page without any animation

#### Scenario: Right arrow on first page has no effect
- **WHEN** the user presses the right arrow key while on the first page
- **THEN** the display remains on the first page without any animation

### Requirement: Search highlight in vertical mode
The system SHALL highlight search query matches in vertical text mode by applying a distinct background color to matching characters.

#### Scenario: Highlight match in vertical text
- **WHEN** a search query is active and matches text in vertical display mode
- **THEN** the matching characters are highlighted with a distinct background color

#### Scenario: Highlight spans across column boundary
- **WHEN** a search query match spans characters that are split across two columns
- **THEN** the matching characters in both columns are highlighted

### Requirement: Swipe gesture page navigation
The system SHALL support horizontal swipe gestures to navigate between pages in vertical display mode. Swipe detection SHALL be implemented within `VerticalTextPage`'s `GestureDetector` (`onPan*` handlers), sharing the same gesture recognizer that handles text selection. The swipe hit area SHALL be the whole content area of `VerticalTextViewer`, NOT the bounding box of the rendered text and NOT the inset area the text is laid out in: a swipe SHALL be recognized regardless of whether a character is painted under the pointer, and regardless of how close to the edge of the viewer it starts. The margin that insets the text SHALL therefore be applied INSIDE the `GestureDetector`, as required by the "Text margin lives inside the gesture area" requirement. The system SHALL use a gesture mode (`undecided`/`selecting`/`swiping`) to early-classify the user's intent based on the initial drag direction. On `onPanDown`, the system SHALL capture the true pointer-down position — in both global and page-local coordinates — and reset the gesture mode to `undecided`. On `onPanStart`, the system SHALL record the anchor character index, resolved from that recorded pointer-down position rather than from the position `onPanStart` reports, but SHALL NOT start visual text selection (deferred selection). On `onPanUpdate`, once the displacement from the start position exceeds 10 pixels (`_kGestureDecisionThreshold`), the system SHALL classify the gesture: if `|dx| > |dy|` the mode becomes `swiping` (no selection visual updates); otherwise the mode becomes `selecting` (deferred selection begins). On `onPanEnd`, if the mode is `swiping` or `undecided`, the system SHALL use `detectSwipeFromDrag` to determine if the gesture constitutes a swipe based on displacement and velocity from `DragEndDetails`; if the mode is `selecting`, the system SHALL notify the text selection result without attempting swipe detection. When velocity is available (fling detected, > 200 px/s), a swipe SHALL be recognized if absolute horizontal displacement exceeds 50 pixels (`kSwipeMinDistance`). When velocity is unavailable (desktop scenario where user stops before releasing, velocity ≈ 0), a swipe SHALL be recognized if absolute horizontal displacement exceeds 80 pixels (`kSwipeMinDistanceWithoutFling`). In both cases, the absolute horizontal displacement SHALL exceed the absolute vertical displacement. When a swipe is detected, the system SHALL clear any active text selection and invoke the `onSwipe` callback. `VerticalTextViewer` SHALL pass an `onSwipe` callback to `VerticalTextPage` to handle page navigation, to the outgoing page of a transition as well as the incoming one: the incoming page starts fully off-screen, so for the first part of the slide every pointer-down over the content area lands on the outgoing page, and a swipe there would otherwise be dropped. The swipe direction-to-page mapping SHALL follow the "content dragging" metaphor consistent with horizontal mode scrolling: a right swipe (finger moves left-to-right, dx > 0) SHALL advance to the next page, and a left swipe (finger moves right-to-left, dx < 0) SHALL return to the previous page. This mirrors horizontal mode where swiping up reveals content below; in vertical text mode, swiping right reveals content to the left (the reading direction). Swipe detection thresholds SHALL be defined as named constants to facilitate future tuning. Page transitions triggered by swipe SHALL be accompanied by a slide animation as defined in the page-transition-animation capability.

#### Scenario: Right swipe advances to next page
- **WHEN** the user performs a right swipe (positive horizontal displacement, finger moves left-to-right) that meets all swipe criteria in vertical mode
- **THEN** the display advances to the next page with a slide animation (content dragging metaphor: drag content rightward to reveal next content on the left)

#### Scenario: Left swipe returns to previous page
- **WHEN** the user performs a left swipe (negative horizontal displacement, finger moves right-to-left) that meets all swipe criteria in vertical mode
- **THEN** the display returns to the previous page with a slide animation

#### Scenario: Swipe during a page transition turns the page again
- **WHEN** the reader swipes while a slide animation is still running, anywhere over the content area
- **THEN** the swipe is recognized and the next page transition begins, as required by the page-transition-animation capability

#### Scenario: Swipe over an area with no text turns the page
- **WHEN** the user swipes over an area of the page where no character is painted, such as the empty left-hand region of a last page whose text does not fill the width
- **THEN** the page turns exactly as it would for a swipe performed over the text

#### Scenario: Right swipe on last page has no effect
- **WHEN** the user performs a right swipe on the last page in vertical mode
- **THEN** the display remains on the last page without any animation

#### Scenario: Left swipe on first page has no effect
- **WHEN** the user performs a left swipe on the first page in vertical mode
- **THEN** the display remains on the first page without any animation

#### Scenario: Slow horizontal drag is not recognized as swipe
- **WHEN** the user performs a horizontal drag with velocity below 200 pixels per second and distance below 80 pixels
- **THEN** the gesture is not recognized as a swipe and text selection operates normally

#### Scenario: Short horizontal movement is not recognized as swipe
- **WHEN** the user performs a horizontal movement with displacement below 50 pixels (with velocity) or below 80 pixels (without velocity)
- **THEN** the gesture is not recognized as a swipe and text selection operates normally

#### Scenario: Primarily vertical drag is not recognized as swipe
- **WHEN** the user performs a drag where vertical displacement exceeds horizontal displacement
- **THEN** the gesture mode becomes `selecting` and text selection operates normally without attempting swipe detection

#### Scenario: Swipe clears active text selection
- **WHEN** a swipe gesture is detected while text is selected
- **THEN** the active text selection is cleared

#### Scenario: Desktop drag with pause before release triggers swipe
- **WHEN** the user drags horizontally more than 80 pixels and pauses before releasing the mouse button (velocity drops to zero)
- **THEN** the gesture is recognized as a swipe using the distance-only fallback threshold

#### Scenario: Horizontal drag does not show selection highlight
- **WHEN** the user performs a primarily horizontal drag (|dx| > |dy| after 10px displacement)
- **THEN** the gesture mode becomes `swiping` and no text selection highlight is displayed during the drag

#### Scenario: Text selection drag does not trigger swipe
- **WHEN** the user performs a primarily vertical or diagonal drag for text selection (|dy| >= |dx| after 10px displacement)
- **THEN** the gesture mode becomes `selecting` and swipe detection is not attempted at pan end

#### Scenario: Very short drag below decision threshold
- **WHEN** the user performs a drag with total displacement below 10 pixels before releasing
- **THEN** the gesture mode remains `undecided`, no text selection highlight is shown, and swipe detection is attempted but does not qualify due to insufficient distance

#### Scenario: Arrow key navigation continues to work alongside swipe
- **WHEN** the user presses left or right arrow keys in vertical mode with swipe support enabled
- **THEN** the arrow key page navigation works identically with slide animation


#### Scenario: Swipe starting within the outer margin turns the page
- **WHEN** the user starts a swipe inside the outer margin of the viewer content area, closer to the edge than the text is laid out, and completes a gesture that meets all swipe criteria
- **THEN** the page turns exactly as it would for a swipe that started over the text

#### Scenario: Swipe starting at the very edge of the viewer turns the page
- **WHEN** the user starts a swipe on the first logical pixel column of the viewer content area, at either the left or the right edge, and completes a gesture that meets all swipe criteria
- **THEN** the page turns, because the gesture recognizer covers the content area edge to edge

### Requirement: Text margin lives inside the gesture area
The margin that insets the vertical text from the edges of the viewer content area SHALL be applied inside `VerticalTextPage`, between its `GestureDetector` and the alignment of the text, rather than outside `VerticalTextPage` in `VerticalTextViewer`. The `GestureDetector`, and therefore the render box of `VerticalTextPage` itself, SHALL cover the whole content area handed to the viewer, leaving no band along any edge in which a pointer reaches no gesture recognizer.

The character hit regions and the pointer positions SHALL remain in the same coordinate space after this margin is applied, so that a tap resolves to the same character it resolved to when the margin was applied outside the page: hit regions are measured relative to the page's outermost render box and therefore already account for the margin, and pointer local positions are reported relative to render boxes that coincide with that same outermost box.

The pagination constants that reserve room for this margin SHALL remain expressed against the full viewer constraints, since `LayoutBuilder` sits outside the margin and the pagination therefore does not depend on where the margin widget is placed.

Decorations painted over the page, such as the bookmark indicator, SHALL NOT consume pointer events. A stack hit test stops at the frontmost child that reports a hit, so a decoration that participates in hit testing would create a dead spot over the page beneath it.

#### Scenario: The page render box covers the full content area including its margin
- **WHEN** a vertical page is rendered inside the viewer
- **THEN** the render box of `VerticalTextPage` SHALL cover the whole content area the viewer was given, and the rendered text SHALL sit inset from its edges by the text margin

#### Scenario: Tap resolves to the same character with the margin inside the gesture area
- **WHEN** the user taps a specific character in vertical mode
- **THEN** the resolved character index SHALL be the character under the pointer, with no offset introduced by the margin

#### Scenario: Hover over the margin resolves to no character
- **WHEN** the pointer hovers over the margin area where no character is painted
- **THEN** the hit test SHALL resolve to no character, no mark enter SHALL be reported, and no error SHALL occur

#### Scenario: Pagination is unchanged by the margin placement
- **WHEN** a document is paginated in vertical mode
- **THEN** the number of pages and the characters on each page SHALL be identical to the result produced when the margin was applied outside `VerticalTextPage`

#### Scenario: Bookmark indicator does not block gestures beneath it
- **WHEN** the user starts a swipe over the area covered by the bookmark indicator on a page that has a bookmark
- **THEN** the gesture SHALL reach the page and the swipe SHALL turn the page

### Requirement: Mouse wheel page navigation
The system SHALL support mouse wheel (scroll) events to navigate between pages in vertical display mode. The `VerticalTextViewer` widget's `Listener` SHALL handle `PointerScrollEvent` via the `onPointerSignal` callback. A downward scroll (`scrollDelta.dy > 0`) SHALL advance to the next page, and an upward scroll (`scrollDelta.dy < 0`) SHALL return to the previous page. This mapping matches the horizontal mode convention where scrolling down reveals further content. Page transitions triggered by wheel events SHALL use the same slide animation as arrow key and swipe navigation (via `_changePage`). The system SHALL ignore wheel events while a page transition animation is in progress (`AnimationController.isAnimating`) to prevent unintended multi-page advancement from rapid scroll events.

#### Scenario: Wheel scroll down advances to next page
- **WHEN** the user scrolls the mouse wheel downward (positive `scrollDelta.dy`) in vertical mode
- **THEN** the display SHALL advance to the next page with a slide animation

#### Scenario: Wheel scroll up returns to previous page
- **WHEN** the user scrolls the mouse wheel upward (negative `scrollDelta.dy`) in vertical mode
- **THEN** the display SHALL return to the previous page with a slide animation

#### Scenario: Wheel scroll down on last page has no effect
- **WHEN** the user scrolls the mouse wheel downward while on the last page in vertical mode
- **THEN** the display SHALL remain on the last page without any animation

#### Scenario: Wheel scroll up on first page has no effect
- **WHEN** the user scrolls the mouse wheel upward while on the first page in vertical mode
- **THEN** the display SHALL remain on the first page without any animation

#### Scenario: Wheel events are ignored during page transition animation
- **WHEN** the user scrolls the mouse wheel while a page transition animation is in progress
- **THEN** the wheel event SHALL be ignored and no additional page transition SHALL be triggered

#### Scenario: Wheel navigation coexists with arrow key navigation
- **WHEN** the user alternates between mouse wheel scrolling and arrow key presses in vertical mode
- **THEN** both input methods SHALL trigger page transitions independently using the same underlying mechanism

#### Scenario: Wheel navigation coexists with swipe navigation
- **WHEN** the user alternates between mouse wheel scrolling and swipe gestures in vertical mode
- **THEN** both input methods SHALL trigger page transitions independently using the same underlying mechanism

#### Scenario: Non-scroll pointer signals are ignored
- **WHEN** a pointer signal event other than `PointerScrollEvent` is received (e.g., `PointerScaleEvent`)
- **THEN** the event SHALL be ignored and no page transition SHALL occur

### Requirement: TTS highlight offset mapping in vertical pages
The VerticalTextPage SHALL correctly compute TTS highlights for any page by converting global TTS text offsets to page-local offsets using the `pageStartTextOffset` property. The TTS highlight computation SHALL count only actual text characters (excluding synthetic newline column separators) when tracking the local text offset, ensuring the highlight position remains accurate regardless of column wrapping.

#### Scenario: TTS highlight on page 1 with no column wrapping
- **WHEN** TTS plays a sentence with TextRange(0, 10) and the text is on page 1 (pageStartTextOffset=0) with no column wrapping
- **THEN** characters at local text offsets 0-9 SHALL be highlighted with green background

#### Scenario: TTS highlight on page 1 with column wrapping
- **WHEN** TTS plays a sentence with TextRange(12, 17) on page 1 where a long line wraps into multiple columns with synthetic newline separators between them
- **THEN** the highlight SHALL correctly identify characters at text offset 12-16, and synthetic newline entries SHALL NOT cause the highlight to drift

#### Scenario: TTS highlight on page 2
- **WHEN** TTS plays a sentence with TextRange(200, 210) and the viewer is on page 2 with pageStartTextOffset=180
- **THEN** characters at local text offsets 20-29 (200-180 to 210-180) SHALL be highlighted

#### Scenario: TTS highlight range outside current page
- **WHEN** TTS plays a sentence with TextRange(50, 60) but the viewer is on page 3 with pageStartTextOffset=300
- **THEN** no characters SHALL be highlighted on this page

#### Scenario: TTS highlight with Ruby text on wrapped columns
- **WHEN** TTS plays a sentence that spans Ruby text entries across wrapped columns with synthetic newline separators
- **THEN** the Ruby text base characters within the TTS range SHALL be correctly identified for highlighting, and synthetic newlines SHALL not shift the offset calculation

### Requirement: 末尾ページでの次ページ操作による次話遷移（2 段階確認）
最終ページで「次ページへ」の入力（左矢印キー、下方向マウスホイール、右スワイプのいずれか）が発生した時、システムは即座にファイル遷移を行わず、以下の 2 段階確認フローに従わなければならない（SHALL）：

1. 隣接ファイル導出 Provider が「次のファイル」を返す場合、ページ番号領域の表示を `現在ページ / 総ページ` から「▶ 次話「`次のファイル名`」へ（もう一度）」というローカライズされたヒント表示に切り替え、同時にタイムアウトタイマー（4 秒）を開始する。
2. タイムアウト前にもう一度同じ「次ページへ」の入力が発生した場合、システムは隣接ファイル遷移操作（`episode-navigation` capability）を呼び、開始位置ヒントを `fromStart` として次のファイルに切り替える。
3. タイムアウトが満了した場合、ヒント表示を解除して通常のページ番号表示に戻す。
4. ヒント表示中に「前ページへ」の入力（右矢印キー、上方向マウスホイール、左スワイプ）が発生した場合、タイマーをキャンセルしヒント表示を解除する。それ自体はページ遷移としては no-op（最終ページの 1 つ前へは戻らない）であってもよいが、最終ページから前へ戻る通常のページ遷移としてもよい。実装はどちらかに統一すること。
5. 「次のファイル」が存在しない場合（最終話の末尾）、ヒント表示は出さず、ページ遷移もファイル遷移も行ってはならない（SHALL NOT）。`episode-source-page` capability の条件を満たす場合は末尾の案内を表示し、満たさない場合は無反応でなければならない（SHALL）。

ヒント表示中はページ番号領域以外の UI（本文、しおり、検索ハイライト等）は変化してはならない（SHALL NOT）。

#### Scenario: 最終ページで次ページ操作 → ヒント表示
- **WHEN** 末尾でない話を縦書きモードで開き、最終ページにいる状態でユーザーが左矢印キーを押す
- **THEN** ページ番号領域の表示が「N / M」から「▶ 次話「`次のファイル名`」へ（もう一度）」に切り替わり、タイムアウトタイマーが開始する

#### Scenario: ヒント表示中に同方向操作 → 次話へ遷移
- **WHEN** ヒント表示中にユーザーが再度左矢印キーを押す
- **THEN** 次のファイルが選択され、表示が次話のコンテンツ冒頭ページに切り替わる

#### Scenario: ヒント表示のタイムアウト
- **WHEN** ヒント表示中にいずれの追加入力もなく 4 秒が経過する
- **THEN** ヒント表示は解除されページ番号領域は「N / M」表示に戻る

#### Scenario: マウスホイールでも同じ 2 段階確認が成立する
- **WHEN** 最終ページで下方向のマウスホイールスクロールが 2 回連続して行われる（タイムアウト内）
- **THEN** 1 回目でヒント表示、2 回目で次話へ遷移する

#### Scenario: 右スワイプでも同じ 2 段階確認が成立する
- **WHEN** 最終ページで右スワイプが 2 回連続して行われる（タイムアウト内）
- **THEN** 1 回目でヒント表示、2 回目で次話へ遷移する

#### Scenario: 最終話の末尾では何もしない
- **WHEN** 元のページを開く対象ではない小説の、最終話（次のファイルが存在しない）の最終ページで左矢印キーを押す
- **THEN** ヒント表示も末尾の案内も出ず、ページ遷移も行われない

#### Scenario: 対象の小説の最終話の末尾では案内が出る
- **WHEN** 元のページを開く対象の小説の最終話の最終ページで、左矢印キー、下方向のマウスホイール、右スワイプのいずれかを入力する
- **THEN** 末尾の案内が表示され、ページ番号の表示は「N / M」のままで、ページ遷移も行われない

### Requirement: 先頭ページでの前ページ操作による前話遷移（2 段階確認、末尾から開始）
先頭ページで「前ページへ」の入力（右矢印キー、上方向マウスホイール、左スワイプのいずれか）が発生した時、システムは前述の次話遷移と対称の 2 段階確認フローに従わなければならない（SHALL）。隣接ファイル導出 Provider が「前のファイル」を返す場合、ヒント表示は「◀ 前話「`前のファイル名`」へ（もう一度）」とし、2 回目の同方向入力で隣接ファイル遷移操作を `fromEnd`（末尾から開始）として呼ばなければならない（SHALL）。前のファイルに切り替わった後、ビューアは初期表示ページを最終ページに設定しなければならない（SHALL）。

「前のファイル」が存在しない場合（最初の話の冒頭）、ヒント表示は出さず、現状の no-op 挙動を維持しなければならない（SHALL）。

#### Scenario: 先頭ページで前ページ操作 → ヒント表示
- **WHEN** 最初の話でない話を縦書きモードで開き、先頭ページ（ページ 1）にいる状態でユーザーが右矢印キーを押す
- **THEN** ページ番号領域の表示が「1 / M」から「◀ 前話「`前のファイル名`」へ（もう一度）」に切り替わる

#### Scenario: ヒント表示中の前話確定 → 前話の最終ページから開始
- **WHEN** 前話ヒント表示中にユーザーが再度右矢印キーを押す
- **THEN** 前のファイルが選択され、表示が前話のコンテンツの最終ページに切り替わる

#### Scenario: 最初の話の冒頭では何もしない
- **WHEN** 最初の話（前のファイルが存在しない）の先頭ページで右矢印キーを押す
- **THEN** ヒント表示は出ず、ページ遷移も行われない

### Requirement: ファイル切替時の初期ページは開始位置 Intent に従う
新しいファイルに切り替わってビューアが再構築された時、システムは `episode-navigation` capability が提供する開始位置 intent provider を 1 度だけ読み取り、その値に従って初期表示ページを決定しなければならない（SHALL）。

- intent が `null` または `fromStart` の場合、初期ページはコンテンツ先頭（ページインデックス 0）でなければならない（SHALL）。
- intent が `fromEnd` の場合、初期ページは最終ページ（ページインデックス `pageCount - 1`）でなければならない（SHALL）。
- 値を読み取った直後、ビューアは intent provider をクリア（`null` に戻す）しなければならない（SHALL）。これは intent のワンショットセマンティクスを保証するため。

ページ数（`pageCount`）はレイアウト確定後にしか分からないため、`fromEnd` のジャンプはレイアウト完了後の post-frame コールバックで実行しなければならない（SHALL）。これは既存の TTS ハイライトジャンプ（`_pendingTtsOffset`）と同一の遅延パターンに従う。

#### Scenario: intent が `fromStart` のファイル切替
- **WHEN** `pendingFileEntryIntentProvider` が `fromStart` の状態で `selectedFileProvider` が新しいファイルに切り替わる
- **THEN** ビューアは新しいファイルのページ 1 を表示し、その後 intent provider は `null` にクリアされる

#### Scenario: intent が `fromEnd` のファイル切替
- **WHEN** `pendingFileEntryIntentProvider` が `fromEnd` の状態で `selectedFileProvider` が新しいファイルに切り替わる
- **THEN** ビューアは新しいファイルの最終ページを表示し、その後 intent provider は `null` にクリアされる

#### Scenario: intent が `null` のファイル切替（通常選択）
- **WHEN** ユーザーがファイル一覧から直接ファイルをタップで選択し、`pendingFileEntryIntentProvider` は `null` のまま `selectedFileProvider` が変化する
- **THEN** ビューアは新しいファイルのページ 1 を表示する

#### Scenario: 開始位置ヒントの消費は 1 度だけ
- **WHEN** `fromEnd` でファイル切替後、ビューアがレイアウト確定までに複数回 `build` を実行する
- **THEN** 最終ページへのジャンプは 1 回だけ発生し、その後の build では intent provider は `null` を返すので追加のジャンプは発生しない

### Requirement: Pagination memoization

The system SHALL memoize the result of vertical pagination so that the expensive full-document layout computation (line flattening, kinsoku line breaking, column grouping, and per-page character-offset calculation) is performed only when its inputs change. The memoization key SHALL consist of the parsed `segments` (compared by identity), the layout `constraints`, the resolved text `style`, and the `columnSpacing`. While these inputs are unchanged, repeated rebuilds (TTS highlight ticks, selection-drag `setState`, page navigation `setState`) SHALL reuse the cached pagination layout without recomputing it. When any keyed input changes, the system SHALL recompute the pagination and the rendered pages SHALL reflect the new input.

Derived per-build values that do NOT affect the page layout — the TTS target page, the set of pages containing bookmarks, and the first line number per page — SHALL be computed outside the memoized layer on each build from the cached layout, so that changes to the bookmark line set or the target line do NOT invalidate the cached pagination layout.

#### Scenario: Unchanged inputs reuse cached pagination
- **WHEN** the vertical text viewer rebuilds with the same `segments`, `constraints`, `style`, and `columnSpacing` (for example, during a TTS highlight tick or a selection drag)
- **THEN** the full-document pagination computation SHALL NOT run again, and the previously computed pages SHALL be reused

#### Scenario: Changed constraints recompute pagination
- **WHEN** the layout `constraints` change (for example, the window is resized)
- **THEN** the pagination SHALL be recomputed and the rendered pages SHALL reflect the new constraints

#### Scenario: Changed font style recomputes pagination
- **WHEN** the text `style` (such as font size) changes
- **THEN** the pagination SHALL be recomputed and the rendered pages SHALL reflect the new style

#### Scenario: Bookmark change does not invalidate cached layout
- **WHEN** only the bookmark line set changes while `segments`, `constraints`, `style`, and `columnSpacing` are unchanged
- **THEN** the cached pagination layout SHALL be reused (not recomputed), and the set of pages marked as containing bookmarks SHALL still reflect the updated bookmark line set

#### Scenario: Target line change does not invalidate cached layout
- **WHEN** only the target line for navigation changes while the pagination inputs are unchanged
- **THEN** the cached pagination layout SHALL be reused (not recomputed), and the computed target page SHALL still reflect the updated target line

### Requirement: Single mark computation per build

The system SHALL compute the mapping of vertical char-entry indices to mark information using a single buffer scan and a single `findMarks` invocation per build. The mapping SHALL carry, for each marked entry, both the mark range information (word, start entry, end entry) and the mark style. The char-entry-index to `MarkStyle` mapping used for rendering mark underlines SHALL be derived from this single mark-range mapping rather than computed by an independent second scan.

#### Scenario: Marks are matched once per build
- **WHEN** the vertical text page builds with a non-empty set of marked words
- **THEN** the mark-matching buffer scan and `findMarks` invocation SHALL run exactly once for that build (not twice)

#### Scenario: Mark style is derived from the mark-range mapping
- **WHEN** a char-entry falls inside a matched mark span
- **THEN** its `MarkStyle` used for rendering SHALL be obtained from the same mark-range mapping that drives hover detection, and SHALL equal the style that the previous two-function implementation produced for that entry

#### Scenario: Unmarked entries have no style
- **WHEN** a char-entry does not fall inside any matched mark span
- **THEN** the mark-range mapping SHALL contain no entry for it and no mark style SHALL be applied

### Requirement: Memoized page-level recomputation

The system SHALL memoize the per-page mark mapping and the TTS highlight set on the vertical text page so that they are recomputed only when their inputs change. While the char-entries, marked words, line-break entry indices, and TTS highlight range are unchanged, rebuilds caused by selection changes or other unrelated state SHALL reuse the cached mark mapping and TTS highlight set without rescanning the buffer.

The system SHALL schedule the post-layout hit-region rebuild (which collects the actual rendered rectangle of every character via `localToGlobal`) only when an input that affects character layout — the char-entries, the text style, or the column layout — has changed. Rebuilds that change only the selection range or the TTS highlight SHALL NOT trigger a hit-region rebuild, because they do not move any character's rendered rectangle.

#### Scenario: Selection drag does not recompute marks
- **WHEN** the vertical text page rebuilds because the selection range changed, while char-entries, marked words, line-break indices, and TTS highlight range are unchanged
- **THEN** the mark mapping and TTS highlight set SHALL be reused from cache and the buffer SHALL NOT be rescanned

#### Scenario: TTS tick does not reschedule hit-region rebuild
- **WHEN** the vertical text page rebuilds because the TTS highlight changed, while char-entries, style, and column layout are unchanged
- **THEN** the post-layout hit-region rebuild SHALL NOT be scheduled

#### Scenario: Layout change reschedules hit-region rebuild
- **WHEN** the char-entries, text style, or column layout change
- **THEN** the post-layout hit-region rebuild SHALL be scheduled so that hit testing reflects the new rendered rectangles

#### Scenario: Rendering output is unchanged by memoization
- **WHEN** the vertical text page renders with any combination of search highlight, TTS highlight, selection, and marks
- **THEN** the displayed characters, highlight styling, selection styling, mark underlines, and hit-test results SHALL be identical to the non-memoized implementation for the same inputs

### Requirement: ページ効果の決定論的オーケストレーション

`VerticalTextViewer` がレイアウト確定後に起こすページ単位の副作用——ターゲット行へのページ飛び、ファイル開始位置 intent（`fromEnd`）による最終ページ飛び、TTS ハイライト位置への自動ページ遷移、現在ページ先頭行のレポート、レイアウト変化時のページ遷移アニメーション停止——は、レイアウト結果と現在の状態から導出される決定として扱われ、その適用は決定論的でなければならない（SHALL）。

レイアウト確定までに `build` が複数回実行されても、各ワンショットのページ効果（ターゲットページ飛び、最終ページ飛び、TTS 自動ナビ）は高々 1 回だけ適用されなければならない（SHALL）。ワンショット効果のトリガとなる状態（最終ページ飛び要求、保留中 TTS オフセット）の消費（クリア）は、効果適用と同じ単一の適用箇所で行われなければならず（SHALL）、レイアウト計算の最中に行ってはならない（SHALL NOT）。

同一 `build` で複数のページ飛び要因が同時に成立した場合、それらは決定論的な固定順（ターゲット行ページ飛び ① の後に最終ページ飛び ③）で適用されなければならず（SHALL）、最終的な表示ページは本リファクタ前の実装と同一でなければならない（SHALL）。レイアウト制約が前回と変化した場合のページ遷移アニメーション停止は、その `build` 内で即座に適用されなければならない（SHALL）。

これらの効果の決定（どの効果をどのページに対して起こすか）は、widget ツリーに依存しない純粋な関数として、不変の入力スナップショット（総ページ数、ターゲットページ、現在ページ、保留中 TTS オフセット、最終ページ飛び要求、ページ別文字オフセット、ページ別先頭行、制約変化の有無、アニメーション進行中か等）から導出可能でなければならない（SHALL）。本要件はページ効果の決定論とワンショット性を規定するものであり、既存のページネーション計算・ナビゲーション・TTS ハイライトオフセット写像の観測可能な挙動は変更しない（SHALL NOT）。

#### Scenario: ワンショットページ効果は build 複数回でも 1 回だけ適用される

- **WHEN** `fromEnd` intent または TTS 自動ナビが保留された状態で、レイアウト確定までにビューアが複数回 `build` を実行する
- **THEN** 対応するページ飛びは高々 1 回だけ適用され、消費後の `build` では同じ効果が再度スケジュールされない

#### Scenario: 同一 build で複数のページ飛びが成立した場合は従来順で適用される

- **WHEN** 同一の `build` でターゲット行によるページ飛び（①）と `fromEnd` による最終ページ飛び（③）が同時に成立する
- **THEN** 両者は決定論的な固定順（① の後に ③）で適用され、最終的な表示ページは従来実装と同じく最終ページになる

#### Scenario: レイアウト制約変化時のアニメーション停止は即時適用

- **WHEN** ページ遷移アニメーション進行中にレイアウト制約が前回と変化する
- **THEN** 進行中のアニメーションはその `build` 内で即座に停止され、繰り越しの遷移は残らない

#### Scenario: 効果の決定が純関数として導出可能

- **WHEN** 総ページ数・ターゲットページ・現在ページ・保留中 TTS オフセット・最終ページ飛び要求・ページ別文字オフセット・ページ別先頭行・制約変化の有無を含む不変スナップショットが与えられる
- **THEN** 起こすべきページ効果（即時ジャンプ先 / アニメ付きジャンプ先 / レポートすべき行 / アニメ停止要否 / hover 非表示要否 / 消費すべきワンショットフラグ）が widget ツリーに依存せず一意に決定できる

#### Scenario: 既存のページ挙動は不変

- **WHEN** ユーザがページ送り、ファイル切替（`fromStart`/`fromEnd`）、TTS 追従、ターゲット行ジャンプを行う
- **THEN** 表示されるページ、ページ遷移アニメーション、初期ページ、先頭行レポートは本要件導入前と同一である
