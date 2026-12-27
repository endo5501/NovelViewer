# Spec Delta

## ADDED Requirements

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

## REMOVED Requirements

### Requirement: Download TTS model files from HuggingFace
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Irodori-TTS と Piper のダウンロードは `irodori-tts-model-download` と `piper-tts-model-download` が定める。取得済みの Qwen3-TTS のモデルは自動では消さず、消し方を README に書く。

### Requirement: Download progress tracking
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Irodori-TTS と Piper のダウンロードは `irodori-tts-model-download` と `piper-tts-model-download` が定める。取得済みの Qwen3-TTS のモデルは自動では消さず、消し方を README に書く。

### Requirement: Detect already downloaded models
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Irodori-TTS と Piper のダウンロードは `irodori-tts-model-download` と `piper-tts-model-download` が定める。取得済みの Qwen3-TTS のモデルは自動では消さず、消し方を README に書く。

### Requirement: Auto-set model directory after download
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Irodori-TTS と Piper のダウンロードは `irodori-tts-model-download` と `piper-tts-model-download` が定める。取得済みの Qwen3-TTS のモデルは自動では消さず、消し方を README に書く。

### Requirement: Download error handling
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: Irodori-TTS と Piper のダウンロードは `irodori-tts-model-download` と `piper-tts-model-download` が定める。取得済みの Qwen3-TTS のモデルは自動では消さず、消し方を README に書く。

### Requirement: Models directory path resolution
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Models base directory resolution」が引き継ぐ。
