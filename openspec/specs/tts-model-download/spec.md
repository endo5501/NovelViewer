## Purpose

Define where the models of every TTS engine are kept: the `models` directory beside the library, derived from the library path. Each engine's own download is specified separately (`irodori-tts-model-download`, `piper-tts-model-download`).

## Requirements

### Requirement: Models base directory resolution
The models base directory SHALL be located at the same level as the NovelViewer library directory. The path SHALL be resolved by taking the parent directory of the library path and appending `models` using the platform's native path joining. Each engine SHALL keep its models in subdirectories of this directory (`irodori-tts-model-download`, `piper-tts-model-download`). If the subdirectory does not exist, it SHALL be created automatically before downloading.

#### Scenario: Resolve the models base directory
- **WHEN** the library path is `~/Documents/NovelViewer`
- **THEN** the models directory is `~/Documents/models`

#### Scenario: Create model subdirectory if not exists
- **WHEN** a download is initiated and the model subdirectory does not exist
- **THEN** the system creates the subdirectory (including any intermediate directories) before downloading

#### Scenario: Tests use platform-native path construction
- **WHEN** tests verify path resolution or compare paths
- **THEN** tests SHALL construct expected paths using `p.join()` from the `path` package instead of hardcoding path separators
