# Spec Delta

## MODIFIED Requirements

### Requirement: Piper model download state management
The system SHALL manage piper model download state using a Riverpod provider with states: idle, downloading (with currentFile and progress), completed (with modelsDir), and error (with message). The state management SHALL follow the same pattern as the Irodori-TTS model download.

#### Scenario: Initial state is idle
- **WHEN** the app starts and no download is in progress
- **THEN** the piper download state is idle

#### Scenario: Download error shows retry option
- **WHEN** a piper model download fails
- **THEN** the state transitions to error with the failure message, and a retry action is available
