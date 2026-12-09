## Purpose

Manage the `voices/` directory for TTS reference audio files alongside the library: auto-create the directory, enumerate `.wav`/`.mp3` files, resolve full paths, open in the platform file manager, and provide add (copy), move, and rename operations with validation.

## Requirements

### Requirement: Voices directory management
The system SHALL manage a `voices` directory at `{LibraryParentDir}/voices/` for storing reference audio files. The system SHALL automatically create the `voices` directory if it does not exist when the directory path is first resolved.

#### Scenario: Resolve voices directory path
- **WHEN** the voices directory path is requested
- **THEN** the system returns `{LibraryParentDir}/voices/` where `LibraryParentDir` is the parent directory of the NovelViewer library path

#### Scenario: Auto-create voices directory
- **WHEN** the voices directory path is resolved and the directory does not exist
- **THEN** the system creates the `voices` directory automatically

#### Scenario: Voices directory already exists
- **WHEN** the voices directory path is resolved and the directory already exists
- **THEN** the system returns the existing path without modification

### Requirement: Voice files are enumerated by the extensions the engine accepts
The system SHALL enumerate audio files in the `voices` directory filtered by the extensions the engine in use accepts as a reference voice. Qwen3-TTS and every variant of Irodori-TTS accept `.wav` and `.mp3`, whichever runtime the variant runs on. The enumeration SHALL return file names sorted alphabetically (case-insensitive), from the top-level `voices` directory only. Files the engine does not accept SHALL be left in the directory untouched.

#### Scenario: List audio files in voices directory
- **WHEN** the voices directory contains files `sample_a.wav`, `narrator.mp3`, `readme.txt`, and `voice_b.wav`, and the engine in use accepts `.wav` and `.mp3`
- **THEN** the enumeration returns `["narrator.mp3", "sample_a.wav", "voice_b.wav"]` (sorted, filtered)

#### Scenario: MP3 files are listed for the speech.cpp engine
- **WHEN** the voices directory contains `sample_a.wav`, `narrator.mp3` and `voice_b.wav`, and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** the enumeration returns `["narrator.mp3", "sample_a.wav", "voice_b.wav"]`

#### Scenario: Unaccepted files stay in the directory
- **WHEN** the voices directory contains `sample_a.wav` and `notes.txt`
- **THEN** the enumeration returns `["sample_a.wav"]`, and `notes.txt` remains in the directory

#### Scenario: Subdirectories are not listed
- **WHEN** the voices directory contains `sample_a.wav` and a subdirectory `old/` holding `voice_c.wav`
- **THEN** the enumeration returns `["sample_a.wav"]`

#### Scenario: Empty voices directory
- **WHEN** the voices directory contains no supported audio files
- **THEN** the enumeration returns an empty list

#### Scenario: Voices directory does not exist
- **WHEN** the voices directory does not exist at enumeration time
- **THEN** the system creates the directory and returns an empty list

### Requirement: Voice file path resolution
The system SHALL resolve a voice file name to a full absolute path by joining the voices directory path with the file name.

#### Scenario: Resolve file name to full path
- **WHEN** a file name `narrator.mp3` is provided for resolution
- **THEN** the system returns `{LibraryParentDir}/voices/narrator.mp3`

### Requirement: Open voices directory in file manager
Where the platform supports opening the voices folder (`platform-capabilities`), the system SHALL provide functionality to open the `voices` directory in the platform's native file manager (Finder on macOS, Explorer on Windows). Where it does not, as on iOS, the control that opens the folder SHALL NOT be presented. On iOS, the folder is reached through the Files app instead.

#### Scenario: Open voices directory on macOS
- **WHEN** the user requests to open the voices directory on macOS
- **THEN** the system opens the `voices` directory in Finder

#### Scenario: Open voices directory on Windows
- **WHEN** the user requests to open the voices directory on Windows
- **THEN** the system opens the `voices` directory in Explorer

#### Scenario: No folder control on iOS
- **WHEN** the voice reference section is shown on iOS
- **THEN** no control to open the voices folder is presented

### Requirement: Add voice file by copy
The system SHALL provide functionality to copy an audio file from an external path into the `voices` directory. The system SHALL validate that the file has a supported extension (`.wav`, `.mp3`) before copying. The system SHALL reject files whose names already exist in the `voices` directory.

#### Scenario: Copy a supported audio file to voices directory
- **WHEN** `addVoiceFile` is called with a path to a `.wav` or `.mp3` file
- **AND** no file with the same name exists in the `voices` directory
- **THEN** the file is copied to the `voices` directory and the copied file name is returned

#### Scenario: Reject unsupported file extension
- **WHEN** `addVoiceFile` is called with a path to a file with an unsupported extension (e.g., `.txt`, `.ogg`)
- **THEN** the system throws an exception indicating the file type is not supported

#### Scenario: Reject duplicate file name
- **WHEN** `addVoiceFile` is called with a path to a file whose name already exists in the `voices` directory
- **THEN** the system throws an exception indicating a file with that name already exists

#### Scenario: Auto-create voices directory before copy
- **WHEN** `addVoiceFile` is called and the `voices` directory does not exist
- **THEN** the system creates the `voices` directory before copying the file

### Requirement: Rename voice file
The system SHALL provide functionality to rename a voice file within the `voices` directory. The system SHALL validate that the new name does not conflict with an existing file. The file extension SHALL be preserved during rename.

#### Scenario: Rename a voice file with a valid new name
- **WHEN** `renameVoiceFile` is called with an existing file name and a valid new name
- **AND** no file with the new name exists in the `voices` directory
- **THEN** the file is renamed in the `voices` directory

#### Scenario: Reject rename to an existing name
- **WHEN** `renameVoiceFile` is called with a new name that matches an existing file in the `voices` directory
- **THEN** the system throws an exception indicating the target name already exists

#### Scenario: Reject rename of a non-existent file
- **WHEN** `renameVoiceFile` is called with a file name that does not exist in the `voices` directory
- **THEN** the system throws an exception indicating the source file does not exist

### Requirement: Save voice file by move
The system SHALL provide functionality to move an audio file from a source path into the `voices/` directory. Unlike the copy operation (`addVoiceFile`), this operation SHALL move (rename) the source file to the destination, avoiding unnecessary duplication. The system SHALL validate that the file has a supported extension (`.wav`, `.mp3`) and that no file with the same name already exists in the `voices/` directory.

#### Scenario: Move a recorded audio file to voices directory
- **WHEN** `moveVoiceFile` is called with a source path to a `.wav` file and a target file name
- **AND** no file with the target name exists in the `voices/` directory
- **THEN** the source file is moved to the `voices/` directory with the target file name
- **AND** the source file no longer exists at the original location

#### Scenario: Reject unsupported file extension on move
- **WHEN** `moveVoiceFile` is called with a target file name that has an unsupported extension (e.g., `.txt`, `.ogg`)
- **THEN** the system throws an exception indicating the file type is not supported

#### Scenario: Reject duplicate file name on move
- **WHEN** `moveVoiceFile` is called with a target file name that already exists in the `voices/` directory
- **THEN** the system throws an exception indicating a file with that name already exists

#### Scenario: Auto-create voices directory before move
- **WHEN** `moveVoiceFile` is called and the `voices/` directory does not exist
- **THEN** the system creates the `voices/` directory before moving the file

### Requirement: Add voice files by picking them
The voice reference section SHALL offer a control that opens the system file picker on every platform, so that a reader can add reference audio files without dragging them. The picker SHALL offer the extensions the engine in use accepts. Each picked file SHALL be added by copy under the rules of "Add voice file by copy". The list SHALL then be refreshed and the reason for each file that could not be added SHALL be shown. Cancelling the picker SHALL change nothing.

#### Scenario: Pick a WAVE file
- **WHEN** the user picks a `.wav` file through the file picker
- **THEN** the file is copied into the `voices` directory and appears in the refreshed list

#### Scenario: Pick a file whose name exists
- **WHEN** the user picks a file whose name already exists in the `voices` directory
- **THEN** the existing file is not overwritten and a message says that the file already exists

#### Scenario: Cancel the picker
- **WHEN** the user closes the file picker without picking a file
- **THEN** the `voices` directory and the list are unchanged and no message is shown

### Requirement: A stored reference voice the engine cannot read is treated as none
When the reference voice the reader selected, or one stored for a segment, has an extension the engine in use does not accept, synthesis SHALL proceed without a reference voice. This matches what the voice selector shows, since it lists only accepted files and shows such a selection as none. The stored selection SHALL NOT be rewritten, so the reader keeps it on a platform whose engine accepts it.

#### Scenario: A stored MP3 selection on iOS
- **WHEN** the reader's stored reference voice is `narrator.mp3` and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** synthesis uses `narrator.mp3`, converted to WAVE, and the selector shows `narrator.mp3`

#### Scenario: A segment's stored MP3 reference on iOS
- **WHEN** a segment stores `narrator.mp3` as its reference voice and the engine in use is a speech.cpp variant of Irodori-TTS
- **THEN** that segment is synthesized with `narrator.mp3` as its reference voice

#### Scenario: A stored selection with an unaccepted extension
- **WHEN** the reader's stored reference voice is `narrator.ogg` and the engine in use does not accept `.ogg`
- **THEN** synthesis runs without a reference voice, the selector shows none, and the stored value remains `narrator.ogg`

#### Scenario: The same selection on the desktop
- **WHEN** the reader's stored reference voice is `narrator.mp3` and the engine in use accepts `.mp3`
- **THEN** synthesis uses `narrator.mp3`
