## Purpose

Browse the local library directory, list episode files for the active novel, and surface per-file TTS status badges.
## Requirements

### Requirement: File listing
The system SHALL list all text files in the selected directory, displayed as a scrollable list in the left column. Each episode file SHALL display a TTS status icon in the trailing position when the episode has TTS data (status `completed` or `partial`).

#### Scenario: Directory contains text files
- **WHEN** a directory containing `.txt` files is selected
- **THEN** all `.txt` files are listed in the left column

#### Scenario: Directory is empty
- **WHEN** a directory containing no `.txt` files is selected
- **THEN** the left column displays a message indicating no text files were found

#### Scenario: Episode with completed TTS shows trailing icon
- **WHEN** a directory contains an episode file with TTS status `completed`
- **THEN** the file's `ListTile` displays a green `check_circle` icon in the trailing position

#### Scenario: Episode with partial TTS shows trailing icon
- **WHEN** a directory contains an episode file with TTS status `partial`
- **THEN** the file's `ListTile` displays an orange `pie_chart` icon in the trailing position

#### Scenario: Episode with no TTS shows no trailing icon
- **WHEN** a directory contains an episode file with no TTS data
- **THEN** the file's `ListTile` does not display a trailing icon

#### Scenario: Trailing icon removed after TTS audio deletion
- **WHEN** a user deletes TTS audio data for an episode and returns to the file browser
- **THEN** the episode's `ListTile` no longer displays a trailing TTS status icon

### Requirement: Numeric prefix sorting
Text files SHALL be sorted by their numeric prefix in ascending order. Files without numeric prefixes SHALL be sorted alphabetically after numbered files.

#### Scenario: Files with numeric prefixes are sorted
- **WHEN** a directory contains files named `001_chapter1.txt`, `010_chapter10.txt`, `002_chapter2.txt`
- **THEN** they are displayed in order: `001_chapter1.txt`, `002_chapter2.txt`, `010_chapter10.txt`

#### Scenario: Files without numeric prefixes are sorted after numbered files
- **WHEN** a directory contains `001_chapter1.txt`, `readme.txt`, `002_chapter2.txt`
- **THEN** they are displayed in order: `001_chapter1.txt`, `002_chapter2.txt`, `readme.txt`

### Requirement: File selection
The user SHALL be able to select a file from the list by tapping on it, and the selected file SHALL be visually highlighted with a high-contrast indicator suitable for both light and dark themes. The selected `ListTile` SHALL display:

- a background fill using `Theme.of(context).colorScheme.secondaryContainer`,
- a 4-pixel wide accent border on the leading (left) edge using `Theme.of(context).colorScheme.primary`,
- the title text rendered with `FontWeight.w600` (semibold).

These three visual treatments combine background tint, an edge accent, and weight emphasis so that the selected row remains identifiable independently of color perception or background contrast. Non-selected rows SHALL retain the default `ListTile` appearance.

#### Scenario: User selects a file
- **WHEN** the user taps on a file in the list
- **THEN** the file is highlighted with the secondaryContainer background fill, primary-color leading accent bar, and semibold title text

#### Scenario: User selects a different file
- **WHEN** the user taps on a different file while one is already selected
- **THEN** the new file receives the full highlight treatment, the previous highlight is removed, and the center column updates to show the new file's content

#### Scenario: Highlight remains visible in dark mode
- **WHEN** the application theme is dark mode and a file is selected
- **THEN** the secondaryContainer background, primary leading accent bar, and semibold title remain clearly distinguishable from non-selected rows

### Requirement: Auto-scroll to keep the selected file visible
The file list SHALL automatically scroll so that the currently selected file's `ListTile` is visible within the viewport whenever the selection changes to a file that is currently off-screen. The scroll SHALL be animated and SHALL position the selected row near the vertical center of the list (`alignment ≈ 0.5`). This requirement governs selection changes only (i.e., when `selectedFileProvider`'s value transitions to a new file path); it SHALL NOT fire on unrelated rebuilds, on directory changes that already reset the list, or when the same file is re-selected. Revealing the selected file when the list is first shown is governed by the "Reveal the selected file when the list is first shown" requirement, which is a separate trigger with its own, non-animated behaviour.

If the selected file is already visible within the viewport, the auto-scroll MAY be skipped or MAY perform a no-op `ensureVisible` call — the visible-row position MUST NOT change in a way that the user perceives as an unwanted jump.

#### Scenario: Selecting an off-screen file scrolls it into view
- **WHEN** the file list contains 200 files and the user selects file #150 while the viewport is showing files #1–#20
- **THEN** the list scrolls so that file #150's `ListTile` becomes visible near the center of the viewport

#### Scenario: Selecting a file already in view does not jump
- **WHEN** the file list viewport is currently showing files #45–#65 and the user selects file #50
- **THEN** the viewport does not perform a perceivable jump; file #50 is highlighted in place

#### Scenario: Re-selecting the same file does not trigger scroll
- **WHEN** file #50 is currently selected and the user taps it again
- **THEN** the file list does not perform an animated scroll

#### Scenario: Manual scrolling is not interrupted by unrelated rebuilds
- **WHEN** the user manually scrolls the file list to inspect a different region while their selected file remains unchanged
- **THEN** the file list does not auto-scroll back to the selected file due to unrelated provider rebuilds (e.g., TTS status updates, theme changes)

#### Scenario: External selection change scrolls the list
- **WHEN** the selection is changed by an action other than tapping the list (e.g., next-episode navigation from the text viewer), and the new file is currently off-screen
- **THEN** the file list scrolls so that the newly selected file's `ListTile` becomes visible

### Requirement: Reveal the selected file when the list is first shown
When the file list is first built after the file browser is mounted, it SHALL position itself so that the currently selected file's `ListTile` is within the viewport, near its vertical center, without the user scrolling. This SHALL happen at most once per mount of the file browser, and SHALL be applied without animation, so that the list already sits at that position on the frame the user first sees it.

This reveal SHALL be driven by the file browser itself, from the fact that it was mounted with a selection already in place. It SHALL NOT depend on knowing whether the browser is presented as a drawer, as a fixed column, or in any other arrangement, so that every path that rebuilds the browser — opening the navigation drawer in the narrow layout, and crossing the shell layout breakpoint by rotating the device or resizing the window — is covered by the same rule.

The reveal SHALL be skipped, leaving the list at its top, when no file is selected, and when the selected file does not belong to the directory the browser is currently showing.

The reveal SHALL NOT fire again for the lifetime of that mount. In particular, navigating into another directory while the browser stays mounted SHALL NOT scroll the new listing toward the selection carried over from the previous directory. Where the list sits when one listing replaces another is otherwise outside this requirement: a scroll position that survives a listing change is existing behaviour of the underlying list and is neither required nor forbidden here.

The reveal SHALL be evaluated against the listing the user actually sees, not against an empty or still-loading one: a build that shows a loading indicator or an empty-directory message SHALL NOT consume the once-per-mount reveal.

The reveal SHALL take effect in the first layout of the list rather than after it. A correction applied once the list has already been laid out composites one frame at the top before it lands, which is visible wherever the browser appears without an opening animation in front of it, and lasts as long as the next frame takes to arrive.

#### Scenario: Reopening the drawer shows the selected file
- **WHEN** the reader is on file #150 of a 200 file novel in the narrow layout, closes the file browser drawer, and opens it again
- **THEN** file #150's `ListTile` is visible near the center of the file list without the reader scrolling

#### Scenario: The first frame showing the list is already placed
- **WHEN** the file browser is mounted with an off-screen file already selected
- **THEN** the first frame that lays the list out already has the selected row inside the viewport, and nothing moves afterwards

#### Scenario: A selection change still animates
- **WHEN** the reader selects an off-screen file in a browser that is already showing a list
- **THEN** the list scrolls to it over time, as required by the "Auto-scroll to keep the selected file visible" requirement, rather than jumping

#### Scenario: Rotating the device shows the selected file
- **WHEN** the reader is on an off-screen file and rotates the device so that the shell crosses the layout breakpoint and the file browser is rebuilt
- **THEN** the selected file's `ListTile` is visible in the rebuilt file list

#### Scenario: No selection leaves the list at the top
- **WHEN** the file browser is mounted while no file is selected
- **THEN** the file list shows its first entries and does not scroll

#### Scenario: A selection from another directory leaves the list at the top
- **WHEN** the file browser is mounted showing a directory that does not contain the currently selected file
- **THEN** the file list shows its first entries and does not scroll

#### Scenario: Navigating into a directory does not reveal again
- **WHEN** the file browser has already revealed the selected file for this mount, the reader scrolls the list back to its first entry, and the reader then navigates into another directory whose listing also contains the selected file
- **THEN** the list stays at the first entry and does not scroll back toward the selected file

#### Scenario: A slow directory load still gets its reveal
- **WHEN** the file browser is mounted with a file already selected while the directory listing is still loading, and the listing arrives afterwards
- **THEN** the selected file's `ListTile` is visible once the listing is shown

### Requirement: Subdirectory navigation
The system SHALL display subdirectories in the file list, allowing the user to navigate into them to view their contents. At any depth within the library, subdirectories whose folder name is registered in the metadata database (i.e. matches a `folder_name`) SHALL be displayed with their novel title instead of the folder name, and SHALL expose a novel context menu on right-click. Parent directory navigation SHALL work correctly on all platforms regardless of the path separator used by the operating system, and SHALL NOT navigate above the library root directory. At any depth, right-clicking a registered novel folder SHALL display a context menu with "更新", "ダウンロード元を開く", "タイトル変更", "移動", "削除" options in that order, where "ダウンロード元を開く" is present only for a novel that has a download source to open.

#### Scenario: Registered novels show titles at any depth
- **WHEN** the user is in any directory within the library and subdirectories exist that are registered in the metadata database
- **THEN** those subdirectories are displayed with the novel title from the database instead of the ID-based folder name, regardless of how deeply they are nested

#### Scenario: Unregistered folders show folder name
- **WHEN** subdirectories exist that are NOT registered in the metadata database (organizational folders or legacy title-based folders)
- **THEN** those subdirectories are displayed with their folder name as-is

#### Scenario: User navigates into a registered novel folder
- **WHEN** the user selects a novel displayed with its database title
- **THEN** the file browser navigates into the corresponding ID-based folder and displays its text files

#### Scenario: User navigates back to parent directory
- **WHEN** the user is inside a subdirectory below the library root
- **THEN** a navigation option to return to the parent directory is available
- **AND** the navigation SHALL use platform-aware path resolution to determine the parent directory

#### Scenario: User navigates back to parent directory on Windows
- **WHEN** the user is inside a subdirectory with a Windows-style path (e.g., `C:\Users\name\NovelViewer\genre\book1`)
- **THEN** the parent directory SHALL be correctly resolved (e.g., `C:\Users\name\NovelViewer\genre`)

#### Scenario: User is at the library root directory
- **WHEN** the user is at the library root directory
- **THEN** the parent navigation control SHALL be disabled (or perform no action) so the file browser does not navigate above the library root

#### Scenario: Context menu includes move option for novels
- **WHEN** ユーザーが、開けるダウンロード元を持つ任意の深さの小説フォルダを右クリックする
- **THEN** コンテキストメニューに「更新」「ダウンロード元を開く」「タイトル変更」「移動」「削除」の5つのオプションがこの順序で表示される

### Requirement: Automatic refresh after download
The file browser SHALL automatically refresh its file listing when a download operation completes.

#### Scenario: Download completes
- **WHEN** a download completes
- **THEN** the file listing is automatically refreshed to include the newly downloaded files

### Requirement: TTS status fetch is observable on failure
When the file browser's TTS status query against the cached `TtsAudioDatabase` fails (e.g., the database is locked or corrupt), the system SHALL log the failure at WARNING level via `Logger('file_browser')` and SHALL fall back to treating all episodes as having no TTS data so that the file listing remains usable. The system SHALL NOT swallow the exception silently.

#### Scenario: TTS status query throws
- **WHEN** the file browser invokes the TTS status query and the database operation throws
- **THEN** a WARNING-level `LogRecord` is emitted on `Logger('file_browser')` containing the exception, and the file listing is rendered with no trailing TTS icons for any file

#### Scenario: TTS status query returns empty map
- **WHEN** the database is healthy but contains no TTS records for the current folder
- **THEN** no log record is emitted (this is the expected empty state, not a failure)

### Requirement: フルネームのホバーツールチップ

ファイルブラウザの各タイルは、カラム幅により名前が省略表示される場合があるため、ホバー時に省略されていないフルネームをツールチップで表示しなければならない（SHALL）。表示には Flutter 標準の `Tooltip` を用い、名前が省略されているか否かに関わらずホバー時は常に表示する。

- フォルダタイルのツールチップ内容は、そのフォルダの表示名（`displayName`）とする。
- ファイルタイルのツールチップ内容は、そのファイル名（`name`）とする。

ツールチップの追加は、既存のタイルのレイアウト・選択時の視覚的強調・タップ挙動を変更してはならない（SHALL NOT）。

ツールチップの起動はホバーに限られなければならない（SHALL）。`Tooltip` が既定で持つタッチ長押しによる起動は無効化しなければならない（SHALL）。フォルダタイルの長押しはコンテキストメニューを開く操作であり、`Tooltip` は自身の長押しレコグナイザをより内側で調停に登録するため、無効化しなければタイトル文字の上でメニューが開かなくなるためである。

#### Scenario: フォルダタイルにホバーすると表示名のフルネームが出る
- **WHEN** ユーザーがフォルダタイルにマウスをホバーする
- **THEN** そのフォルダの `displayName` のフルネームがツールチップで表示される

#### Scenario: ファイルタイルにホバーするとファイル名のフルネームが出る
- **WHEN** ユーザーがファイルタイルにマウスをホバーする
- **THEN** そのファイルの `name` のフルネームがツールチップで表示される

#### Scenario: 選択中のファイルタイルでもツールチップが表示される
- **WHEN** あるファイルが選択され装飾が適用された状態で、ユーザーがそのタイルにホバーする
- **THEN** ファイル名のフルネームがツールチップで表示され、選択時の背景・先頭アクセントバー・太字タイトルの装飾は維持される

#### Scenario: タイトル文字を長押ししてもツールチップは出ない
- **WHEN** ユーザーがフォルダタイルのタイトル文字の上を長押しする
- **THEN** ツールチップは表示されず、コンテキストメニューが表示される

### Requirement: Reliable focus and preserved standard keyboard operation
ファイルブラウザ（左カラム）は `Drawer` の中にあり、閉じている間はツリーに存在しない。したがって「起動直後にファイルブラウザがキーボードフォーカスを保持する」という形は取れない。代わりに、キーボードだけでファイルブラウザへ到達できることを要件とする。

アプリは読書セッションの復元が決着した時点で `Drawer` を開かなければならない（SHALL）。`Drawer` が開いたとき、フォーカスは `Drawer` 自身のスコープへ移らなければならず（SHALL）、そこからの標準の方向移動でファイルブラウザのタイル/タブ/ボタンへ到達できなければならない（SHALL）。`toggleFileBrowser`（既定Tab）で開いた場合も同様とする（SHALL）。

ファイルブラウザにフォーカスがある間、Flutter標準のフォーカス操作（方向移動によるタイル/タブ/ボタン間の移動、Enter/Spaceによる選択・フォルダ移動・タブ切替・新規フォルダ作成などの実行）が維持されなければならない（SHALL）。ファイルブラウザに独自のキーボードナビゲーション（`selectedFileProvider`を直接動かす等）を新設してはならない（SHALL NOT）。

#### Scenario: 起動直後はファイルブラウザにフォーカスがある
- **WHEN** アプリが起動し、読書セッションの復元が決着して `Drawer` が開く
- **THEN** フォーカスは `Drawer` のスコープにあり、矢印キーを押すとファイルブラウザ内の要素へ移動する

#### Scenario: ペイン切替でファイルブラウザへ確実にフォーカスが入る
- **WHEN** 小説画面にフォーカスがある状態で `toggleFileBrowser`（既定Tab）を押す
- **THEN** `Drawer` が開き、続く矢印キーでファイルブラウザ内の要素へフォーカスが移動して標準のフォーカス操作が可能になる

#### Scenario: フォーカス時に標準の矢印キー操作が機能する
- **WHEN** ファイルブラウザにフォーカスがある状態でカーソルキーを押す
- **THEN** 矢印キーはページ送りに横取りされず、Flutter標準の方向フォーカス移動としてタイル/タブ/ボタン間を移動できる

#### Scenario: 標準操作で小説を選択できる
- **WHEN** ファイルブラウザにフォーカスがあり、フォーカスされたファイル行でEnter/Spaceを押す
- **THEN** そのファイルが選択され、`Drawer` が閉じて小説画面に内容が表示される

### Requirement: Toolbar menu for the novel being browsed
The file browser toolbar SHALL provide a "…" button that opens the context menu of the novel being browsed. The novel being browsed is the nearest registered novel folder at or above the file browser's current directory, within the library. The episode shown in the text viewer SHALL NOT affect which novel is chosen. The button's tooltip SHALL be provided in en, ja and zh.

#### Scenario: Opening the menu inside a novel folder
- **WHEN** the file browser shows a registered novel folder and the user presses the "…" button
- **THEN** the context menu of that novel appears next to the button

#### Scenario: Inside a subfolder of a novel
- **WHEN** the file browser shows an unregistered subfolder inside a registered novel folder and the user presses the "…" button
- **THEN** the menu acts on the enclosing registered novel, not on the subfolder

#### Scenario: No episode is open
- **WHEN** the file browser shows a registered novel folder and the text viewer shows no episode
- **THEN** the "…" button is enabled and opens that novel's menu

### Requirement: Toolbar menu is disabled where there is no novel
The "…" button SHALL remain visible but disabled when no novel being browsed can be determined.

#### Scenario: At the library root or in an organizational folder
- **WHEN** the file browser shows the library root, or an organizational folder that is not inside a registered novel folder
- **THEN** the "…" button is shown disabled

#### Scenario: Novel list still loading
- **WHEN** the list of registered novels has not finished loading
- **THEN** the "…" button is shown disabled, and becomes enabled once the list has loaded and the current directory resolves to a novel

### Requirement: Toolbar menu matches the folder tile menu
The menu opened from the "…" button SHALL have the same entries, in the same order, under the same display conditions, and with the same behavior as the menu opened by right-clicking or long-pressing that novel's folder tile.

#### Scenario: Same entries as the folder tile menu
- **WHEN** the menu for a novel is opened from the "…" button and from its folder tile under the same conditions
- **THEN** the entries and their order are identical

#### Scenario: Unavailable features stay hidden
- **WHEN** a feature's entry is hidden from the folder tile menu because the feature is unavailable
- **THEN** that entry is also absent from the menu opened from the "…" button

### Requirement: Toolbar menu keeps the reader's place
Opening or dismissing the menu from the "…" button SHALL NOT change the file browser's current directory or close the open episode. The current directory and the open episode SHALL change only as a result of a chosen operation that moves or deletes the novel.

#### Scenario: Dismissing the menu
- **WHEN** the user opens the menu from the "…" button while an episode is open and dismisses it without choosing an entry
- **THEN** the current directory and the open episode are unchanged

#### Scenario: Returning from an operation
- **WHEN** the user opens the reference source dialog, the bulk generation screen or the audio transfer screen from the menu while an episode is open, and then closes it
- **THEN** the current directory and the open episode are unchanged

#### Scenario: Moving the novel being browsed
- **WHEN** the user moves the novel from the toolbar menu while one of its episodes is open
- **THEN** the file browser shows the novel at its new location and the episode remains open

#### Scenario: Moving the novel fails
- **WHEN** the move of the novel being browsed is refused or fails while one of its episodes is open
- **THEN** an error is shown, and the file browser still shows the novel at its original location with the episode open

#### Scenario: Deleting the novel being browsed
- **WHEN** the user chooses delete from the toolbar menu and confirms while one of the novel's episodes is open
- **THEN** the novel is deleted, the file browser shows the folder that contained it, and the episode is closed

#### Scenario: Deleting the novel fails
- **WHEN** deleting the novel being browsed fails and its folder still exists
- **THEN** an error is shown, and the file browser still shows the novel with the episode open

### Requirement: A novel is out of use while it is moved or deleted
Before moving or deleting a novel, the system SHALL close its open episode and wait for that episode's read-aloud to end. Read-aloud of an episode outside the novel SHALL continue and SHALL NOT delay the operation. Until the operation finishes, the system SHALL NOT accept other input.

#### Scenario: The novel is being read aloud
- **WHEN** the user moves or deletes a novel while one of its episodes is being read aloud
- **THEN** read-aloud stops, and the move or delete begins only after it has ended

#### Scenario: Another novel is being read aloud
- **WHEN** the user moves or deletes a novel while an episode outside it is being read aloud
- **THEN** the operation proceeds without waiting, and read-aloud continues

#### Scenario: Tapping the listing during a move
- **WHEN** the user taps a folder in the listing before the move has finished
- **THEN** the folder is not entered, and the listing accepts input again once the move has finished

### Requirement: Novel menu opens the download source
The novel context menu SHALL provide an entry, placed directly after "更新", that opens the URL the novel was downloaded from in the operating system's default browser, outside the application. Choosing it SHALL NOT change the file browser's current directory or close the open episode. The entry's label SHALL be provided in en, ja and zh.

#### Scenario: Opening the source from the folder tile menu
- **WHEN** the user opens a novel's menu by right-clicking or long-pressing its folder tile and chooses "ダウンロード元を開く"
- **THEN** the URL stored for that novel opens in the default browser

#### Scenario: Opening the source from the toolbar menu
- **WHEN** the user opens the menu of the novel being browsed from the "…" button while an episode is open and chooses "ダウンロード元を開く"
- **THEN** the URL stored for that novel opens in the default browser
- **AND** the current directory and the open episode are unchanged

### Requirement: Download source entry names the site
The download source entry SHALL show the host name of the URL it opens, so that the user can tell which site the novel came from without opening the browser.

#### Scenario: Host name is shown
- **WHEN** the user opens the menu of a novel downloaded from `https://kakuyomu.jp/works/123`
- **THEN** the "ダウンロード元を開く" entry shows `kakuyomu.jp`

#### Scenario: Sites of the same family are told apart
- **WHEN** the user opens the menu of a novel downloaded from `https://novel18.syosetu.com/n1234ab/`
- **THEN** the entry shows `novel18.syosetu.com`

### Requirement: Download source entry is shown only where there is one source
The download source entry SHALL be shown only for a registered novel that is not a generic web collection and whose stored URL is an http or https URL with a host. Otherwise the entry SHALL be absent, and the other entries SHALL be unaffected.

#### Scenario: Generic web collection
- **WHEN** the user opens the menu of a generic web collection, whether or not it contains articles
- **THEN** the menu has no "ダウンロード元を開く" entry

#### Scenario: Organizational folder
- **WHEN** the user opens the menu of a folder that is not a registered novel
- **THEN** the menu has no "ダウンロード元を開く" entry

#### Scenario: Stored URL cannot be opened as a web page
- **WHEN** the user opens the menu of a novel whose stored URL is empty, malformed, or uses a scheme other than http or https
- **THEN** the menu has no "ダウンロード元を開く" entry

### Requirement: Failure to open the download source is reported
When the browser cannot be opened, the system SHALL show a message saying so, in the application's display language. The message SHALL NOT be covered by the file browser.

#### Scenario: Browser cannot be opened
- **WHEN** the user chooses "ダウンロード元を開く" and the operating system fails to open the URL
- **THEN** a message says that the download source could not be opened
- **AND** the current directory and the open episode are unchanged
