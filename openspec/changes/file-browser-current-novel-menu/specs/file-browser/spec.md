# Spec Delta

## ADDED Requirements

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
