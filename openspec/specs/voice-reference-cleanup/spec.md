# voice-reference-cleanup Specification

## Purpose

Lets the user clean a reference voice in the `voices/` folder (steady background noise, mouth clicks in pauses, long leading and trailing silence) and save the result as a new reference, since the TTS engine reproduces the noise a reference carries.

## Requirements

### Requirement: Cleanup is opened for the selected reference
The voice reference section SHALL offer a control to clean up the reference currently selected. The control SHALL NOT be shown when no reference is selected. It SHALL open a cleanup dialog for that file.

#### Scenario: Control shown for a selected reference
- **WHEN** the voice reference section shows `narrator.wav` as the selected reference
- **THEN** a cleanup control is shown, and activating it opens the cleanup dialog for `narrator.wav`

#### Scenario: No control without a selection
- **WHEN** the voice reference section shows no reference selected
- **THEN** no cleanup control is shown

### Requirement: Cleanup reads WAV and MP3 references
The cleanup SHALL read a WAV reference in 16-bit or 24-bit PCM or 32-bit IEEE float, including `WAVE_FORMAT_EXTENSIBLE` with those sample formats, and an MP3 reference. It SHALL mix the channels to mono and keep the sample rate. Any other file SHALL be refused with a message that names the file and the reason, and nothing SHALL be written.

#### Scenario: Stereo 16-bit WAV is read
- **WHEN** the cleanup reads a stereo 16-bit PCM WAV at 44100 Hz
- **THEN** it processes one mono signal at 44100 Hz, the mean of the two channels

#### Scenario: MP3 reference is read
- **WHEN** the cleanup reads an MP3 reference and the MP3 decoder is available
- **THEN** it processes the decoded audio, mixed to mono, at the MP3's sample rate

#### Scenario: Unsupported WAV format is refused
- **WHEN** the cleanup reads a WAV holding 8-bit PCM or a compressed format
- **THEN** the dialog shows a message naming the file and the unsupported format, and no file is written

#### Scenario: MP3 decoder unavailable
- **WHEN** the cleanup reads an MP3 reference and the MP3 decoder library cannot be opened
- **THEN** the dialog shows a message that MP3 cannot be decoded in this build, and no file is written

### Requirement: Steady noise reduction
When noise reduction is selected, the cleanup SHALL estimate the steady noise from the quietest part of the reference and attenuate, per frequency, the parts of the signal that do not rise above that noise. Frames that are digital silence SHALL NOT be used for the estimate. The strength SHALL be one of weak, medium and strong, strong being the default.

#### Scenario: Noise in pauses is lowered
- **WHEN** noise reduction at strong is applied to a reference whose pauses hold white noise 25 dB below its speech
- **THEN** the noise level in the pauses of the result is at least 20 dB lower than in the input

#### Scenario: Speech level is kept
- **WHEN** noise reduction at strong is applied to a reference whose pauses hold white noise 25 dB below its speech
- **THEN** the level of the speech parts of the result is within 3 dB of the input

#### Scenario: A clean reference is left nearly as it is
- **WHEN** noise reduction is applied to a reference whose quiet parts are digital silence or lie more than 50 dB below its speech
- **THEN** the level of the speech parts of the result is within 1 dB of the input

#### Scenario: Weaker strength removes less
- **WHEN** the same noisy reference is processed at weak and at strong
- **THEN** the noise left in the pauses is higher at weak than at strong

### Requirement: Noise reduction needs a quiet part
When noise reduction is selected and the reference has no part quiet enough to estimate the noise from, the cleanup SHALL skip noise reduction, apply the other selected steps, and tell the user that the noise could not be estimated.

#### Scenario: Reference without a pause
- **WHEN** noise reduction is selected for a reference whose quietest tenth is within 15 dB of its speech level
- **THEN** noise reduction is not applied, the other selected steps are, and the dialog says the noise could not be estimated

### Requirement: Mouth click removal in pauses
When click removal is selected, the cleanup SHALL find short broadband pulses, 5 ms or shorter, that stand in a pause: quiet just before and just after them. It SHALL lower each one to the level of the pause around it. Audio outside the removed pulses SHALL be left unchanged, so consonants inside speech are not touched.

#### Scenario: Clicks in a pause are removed
- **WHEN** click removal is applied to a reference with two 2 ms pulses in the silence before its speech starts
- **THEN** both pulses are lowered to the level of the silence around them

#### Scenario: Audio outside the clicks is unchanged
- **WHEN** click removal is applied to a reference with pulses in a pause
- **THEN** every sample more than 2 ms from a removed pulse is unchanged

#### Scenario: A burst that runs into speech is kept
- **WHEN** click removal is applied to a reference with a short burst followed within 10 ms by speech, as at the release of a plosive
- **THEN** the burst is left unchanged

### Requirement: Leading and trailing silence trimming
When trimming is selected, the cleanup SHALL cut the silence before the first sound and after the last sound of the reference, keeping a margin of 0.1 s on each side with a short fade at the new ends. Silence inside the reference SHALL be kept. Trimming SHALL be off by default.

#### Scenario: Long silence at both ends
- **WHEN** trimming is applied to a reference with 1.0 s of silence before its speech and 0.8 s after it
- **THEN** the result starts 0.1 s before the speech and ends 0.1 s after it

#### Scenario: Pauses inside are kept
- **WHEN** trimming is applied to a reference with a 0.5 s pause between two phrases
- **THEN** the 0.5 s pause is in the result

#### Scenario: Trimming off by default
- **WHEN** the cleanup dialog opens
- **THEN** noise reduction at strong and click removal are selected, and trimming is not

### Requirement: Processing runs without blocking the interface
The cleanup SHALL process audio away from the interface thread and show that it is working while it runs. Closing the dialog during processing SHALL discard the result.

#### Scenario: Interface stays responsive
- **WHEN** the cleanup is processing a 15 s reference
- **THEN** the dialog shows a progress indicator and the app keeps responding to input

#### Scenario: Closing during processing
- **WHEN** the user closes the dialog while processing runs
- **THEN** no file is saved to the `voices/` folder and no temporary file of the cleanup is left behind

### Requirement: Before and after can be heard and compared
After processing, the dialog SHALL let the user play the original and the processed audio. It SHALL show a summary: the noise level of the pauses before and after, the number of clicks removed, and the length before and after. Changing an option SHALL require processing again before the processed audio can be played or saved.

#### Scenario: Play both versions
- **WHEN** processing has finished
- **THEN** the user can play the original reference and the processed audio, each from the dialog

#### Scenario: Summary after processing
- **WHEN** processing has finished with click removal selected and two clicks found
- **THEN** the dialog shows the pause noise level before and after, "2" clicks removed, and both lengths

#### Scenario: Option changed after processing
- **WHEN** the user changes the noise reduction strength after processing
- **THEN** playing and saving the processed audio are unavailable until it is processed again

### Requirement: The result is saved as a new reference
Saving SHALL write the processed audio as a 16-bit PCM mono WAV into the `voices/` folder under a name the user can edit. The default name SHALL be the original's name with `_clean` before the `.wav` extension. The original file SHALL NOT be changed. A name already in the folder SHALL be refused. After saving, the new file SHALL become the selected reference.

#### Scenario: Save under the default name
- **WHEN** the user saves the processed audio of `りりむ.mp3` without editing the name
- **THEN** `りりむ_clean.wav` is written to the `voices/` folder, `りりむ.mp3` is unchanged, and `りりむ_clean.wav` becomes the selected reference

#### Scenario: Name already taken
- **WHEN** the user tries to save under a name that already exists in the `voices/` folder
- **THEN** the dialog says the name is taken, and nothing is written

#### Scenario: Temporary files removed when the dialog closes
- **WHEN** the dialog closes, whether or not the result was saved
- **THEN** no temporary file written for playback or saving is left behind
