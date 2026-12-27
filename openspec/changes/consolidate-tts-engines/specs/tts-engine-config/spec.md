# Spec Delta

## ADDED Requirements

### Requirement: TtsEngineConfig is sealed over the offered engines
The system SHALL define `TtsEngineConfig` as a sealed class with two subclasses: `PiperEngineConfig` and `IrodoriEngineConfig`. Each subclass SHALL carry only the fields that the corresponding TTS engine consumes. Common fields (`modelDir`, `sampleRate`) SHALL live on the base class; engine-specific fields (Piper: `dicDir`, `lengthScale`, `noiseScale`, `noiseW`; Irodori: `refWavPath`) SHALL live on their respective subclasses. The `IrodoriEngineConfig.modelLoadKey` SHALL include only the engine type and `modelDir`, so that synthesis-time parameters (refWavPath, caption) do not trigger model reloads.

#### Scenario: Piper config carries Piper-only fields
- **WHEN** a `PiperEngineConfig` instance is constructed with `modelDir`, `sampleRate`, `dicDir`, `lengthScale`, `noiseScale`, `noiseW`
- **THEN** the instance exposes those fields and does not have Irodori-only fields (e.g., `refWavPath`)

#### Scenario: Irodori config carries Irodori-only fields
- **WHEN** an `IrodoriEngineConfig` instance is constructed with `modelDir`, `sampleRate: 48000`, and optional `refWavPath`
- **THEN** the instance exposes those fields and does not have Piper-only fields (e.g., `dicDir`)

#### Scenario: Irodori modelLoadKey excludes synthesis-time parameters
- **WHEN** two `IrodoriEngineConfig` instances share the same `modelDir` but differ in `refWavPath`
- **THEN** their `modelLoadKey` values are equal (no model reload between them)

#### Scenario: Sealed switch is exhaustive
- **WHEN** code uses a Dart `switch` on a `TtsEngineConfig` value
- **THEN** the compiler SHALL require `PiperEngineConfig` and `IrodoriEngineConfig` arms (sealed exhaustiveness)

### Requirement: Engine config is resolved from providers
The system SHALL provide a `TtsEngineConfig.resolveFromRef(WidgetRef ref, TtsEngineType type)` factory and an equivalent `TtsEngineConfig.resolveFromReader(T Function<T>(ProviderListenable<T>) read, TtsEngineType type)` that builds the appropriate subclass from the current Riverpod state, covering both engine types. The factory SHALL use `read` (not `watch`) for the underlying providers so the call does not subscribe the caller to rebuilds. For `TtsEngineType.irodori`, the factory SHALL resolve the model directory and the voice reference (`ttsRefWavPathProvider` / the voice library).

#### Scenario: Resolve Piper config
- **WHEN** `resolveFromRef(ref, TtsEngineType.piper)` is called and the Piper providers expose `modelDir="/m/p"`, `sampleRate=22050`, `dicDir="/dic"`, `lengthScale=1.0`, `noiseScale=0.667`, `noiseW=0.8`
- **THEN** the result is a `PiperEngineConfig` with those exact values

#### Scenario: Resolve Irodori config
- **WHEN** `resolveFromRef(ref, TtsEngineType.irodori)` is called and the Irodori providers expose `modelDir="/m/i"`, and voice reference `"/voices/ref.wav"`
- **THEN** the result is an `IrodoriEngineConfig` with those exact values and `sampleRate=48000`

#### Scenario: Resolution does not subscribe to rebuilds
- **WHEN** `resolveFromRef(ref, ...)` is called inside a widget build method
- **THEN** the underlying providers are read via `ref.read` (not `ref.watch`), so updates to those providers do not trigger rebuilds of the calling widget

## REMOVED Requirements

### Requirement: TtsEngineConfig sealed type
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「TtsEngineConfig is sealed over the offered engines」が引き継ぐ。

### Requirement: Resolve engine config from providers
**Reason**: 廃止したエンジンやモデルのシナリオを含むため、書き直した。
**Migration**: 「Engine config is resolved from providers」が引き継ぐ。
