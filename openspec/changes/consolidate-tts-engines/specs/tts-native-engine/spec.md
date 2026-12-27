# Spec Delta

## REMOVED Requirements

### Requirement: TTS shared library build
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: C API for model lifecycle
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: C API for text-to-speech synthesis
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: C API for speaker embedding extraction
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: C API for speaker embedding file I/O
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: Dart FFI bindings for speaker embedding operations
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: MP3 audio decoding via minimp3
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: C API for language configuration
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: Dart FFI bindings
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: TtsEngine language configuration
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: TtsIsolate language support
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: Unicode file path support on Windows
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: 64-bit file seek for large GGUF files on Windows
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: Model load failure error output
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: GPU-safe codebook normalization
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: WAV reference audio accepts WAVE_FORMAT_EXTENSIBLE
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: WAV parsing tolerates trailing corruption after a complete parse
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。

### Requirement: Unreliable data sizes do not decode trailing chunks as audio
**Reason**: Qwen3-TTS を廃止するため。
**Migration**: 読み上げには Irodori-TTS（speech.cpp）か Piper を使う。`tts_engine_type` に `qwen3` が保存されていれば既定のエンジンとして扱う（`tts-engine-selection`）。
