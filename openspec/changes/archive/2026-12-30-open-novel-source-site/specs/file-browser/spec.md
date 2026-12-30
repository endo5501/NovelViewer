# Spec Delta

## MODIFIED Requirements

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

## ADDED Requirements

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
