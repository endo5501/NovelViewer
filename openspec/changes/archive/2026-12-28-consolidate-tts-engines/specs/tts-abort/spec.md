# Spec Delta

## ADDED Requirements

### Requirement: The abort handle needs no engine library
The app SHALL allocate the abort handle itself, without opening any engine library, so that a build that lacks an engine's library can still start a speech session and report the missing library when that engine is loaded.

#### Scenario: Spawn without engine libraries
- **WHEN** `TtsIsolate.spawn()` runs in a build that carries no speech engine library
- **THEN** the abort handle is still created, and `TtsIsolate.abort()` performs no invalid memory access

## MODIFIED Requirements

### Requirement: TtsIsolate dispose waits for abort completion
The `TtsIsolate.dispose()` method SHALL call `abort()` first when the model is loaded, then wait for the synthesis to terminate (indicated by receiving a response or the Isolate becoming responsive to `DisposeMessage`), then send `DisposeMessage` for graceful cleanup, and finally free the abort handle after the worker Isolate has terminated. The timeout for waiting SHALL remain at 2 seconds, but since abort causes rapid termination, force-kill should rarely be needed.

#### Scenario: Dispose during active synthesis
- **WHEN** `dispose()` is called while synthesis is running
- **THEN** `abort()` is called first (writing to the abort handle), the synthesis terminates, the Isolate processes `DisposeMessage`, the loaded model is freed, GPU memory is released, and the abort handle is freed after the worker exits

#### Scenario: Dispose when idle
- **WHEN** `dispose()` is called while no synthesis is running
- **THEN** `DisposeMessage` is sent and processed normally, and the abort handle is freed after the worker exits

### Requirement: TtsIsolate owns the abort handle lifecycle
The `TtsIsolate` SHALL create exactly one abort handle when it spawns its worker Isolate, expose the handle's stable native address to the main Isolate, and free the handle only after the worker Isolate has terminated. `TtsIsolate.abort()` SHALL signal abort by writing to this handle (from the main Isolate), never by dereferencing a synthesis context pointer. The handle's address SHALL remain constant across any number of `loadModel` calls.

#### Scenario: Handle created once at spawn
- **WHEN** `TtsIsolate.spawn()` completes
- **THEN** exactly one abort handle has been created and its native address is available to the main Isolate before any model is loaded

#### Scenario: Abort target is stable across model reloads
- **WHEN** `loadModel` is called multiple times (including engine/model switches) on the same `TtsIsolate`
- **THEN** the address used by `TtsIsolate.abort()` is unchanged and always points to the live abort handle

#### Scenario: Abort before any model is loaded is memory-safe
- **WHEN** `TtsIsolate.abort()` is called after `spawn()` but before any successful `loadModel`
- **THEN** the call writes to the existing abort handle and performs no invalid memory access

#### Scenario: Handle freed after worker termination on dispose
- **WHEN** `TtsIsolate.dispose()` runs and the worker Isolate exits (gracefully or via force-kill on timeout)
- **THEN** the abort handle is freed only after the worker has terminated, so no isolate reads the flag after it is freed

## REMOVED Requirements

### Requirement: C API for synthesis abort
**Reason**: Qwen3-TTS を廃止するため。この要件は qwen3-tts.cpp の C API とその呼び出しを定めている。
**Migration**: 中断フラグはアプリが持ち、`TtsIsolate` が管理する（この spec の残りの要件）。Irodori-TTS がフラグを読む規則は `irodori-speech-cpp-engine` が定める。

### Requirement: Abort callback and code-level abort checks
**Reason**: Qwen3-TTS を廃止するため。この要件は qwen3-tts.cpp の C API とその呼び出しを定めている。
**Migration**: 中断フラグはアプリが持ち、`TtsIsolate` が管理する（この spec の残りの要件）。Irodori-TTS がフラグを読む規則は `irodori-speech-cpp-engine` が定める。

### Requirement: Dart FFI bindings for abort
**Reason**: Qwen3-TTS を廃止するため。この要件は qwen3-tts.cpp の C API とその呼び出しを定めている。
**Migration**: 中断フラグはアプリが持ち、`TtsIsolate` が管理する（この spec の残りの要件）。Irodori-TTS がフラグを読む規則は `irodori-speech-cpp-engine` が定める。

### Requirement: TtsEngine abort method
**Reason**: Qwen3-TTS を廃止するため。この要件は qwen3-tts.cpp の C API とその呼び出しを定めている。
**Migration**: 中断フラグはアプリが持ち、`TtsIsolate` が管理する（この spec の残りの要件）。Irodori-TTS がフラグを読む規則は `irodori-speech-cpp-engine` が定める。

### Requirement: Abort handle with model-reload-independent lifetime
**Reason**: Qwen3-TTS を廃止するため。この要件は qwen3-tts.cpp の C API とその呼び出しを定めている。
**Migration**: 中断フラグはアプリが持ち、`TtsIsolate` が管理する（この spec の残りの要件）。Irodori-TTS がフラグを読む規則は `irodori-speech-cpp-engine` が定める。
