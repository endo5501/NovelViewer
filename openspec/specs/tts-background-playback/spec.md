# tts-background-playback Specification

## Purpose

Lets the reader keep listening to an episode's generated audio on iOS while the screen is locked or another app is in front, and control that playback from outside the app.

## Requirements

### Requirement: Generated audio keeps playing while the iOS app is in the background
On iOS, playback of an episode started in the foreground SHALL continue through its generated segments while the screen is locked or another app is in front, until the end of the episode. Playback SHALL NOT depend on the ring/silent switch.

#### Scenario: Screen is locked during playback
- **WHEN** a fully generated episode is playing and the reader locks the screen
- **THEN** every remaining segment plays in order without the reader touching the device, and playback ends after the last one

#### Scenario: Another app is opened during playback
- **WHEN** a fully generated episode is playing and the reader switches to an app that plays no audio
- **THEN** playback continues across segment boundaries

#### Scenario: Playback ends in the background
- **WHEN** the last segment finishes while the app is in the background
- **THEN** the playback state is "stopped" and the next episode is not started

### Requirement: The viewer catches up when the app returns to the foreground
When the app returns to the foreground during playback, the text viewer SHALL show the segment being played, highlighted, in both horizontal and vertical modes. Returning to the foreground SHALL NOT itself stop or restart playback.

#### Scenario: Return after several pages were read aloud
- **WHEN** playback has advanced several pages in the background and the reader returns to the app
- **THEN** the viewer shows the page or scroll position containing the current segment, with its highlight, and the audio continues uninterrupted

#### Scenario: Return after playback has ended
- **WHEN** playback finished in the background and the reader returns to the app
- **THEN** no highlight is shown and the controls offer to play the episode again

### Requirement: Now playing information is shown by the system
On iOS, while an episode is playing or paused, the system's now playing display SHALL show the novel's title and the episode's name, and whether it is playing or paused. The information SHALL be removed when playback stops or ends.

#### Scenario: Lock screen shows the episode
- **WHEN** an episode is playing and the reader looks at the lock screen
- **THEN** the novel's title and the episode's name are shown with a pause control

#### Scenario: Novel title is unknown
- **WHEN** the novel's folder has no stored title
- **THEN** the folder's name is shown in place of the title

#### Scenario: Information is removed on stop
- **WHEN** playback is stopped or reaches the end of the episode
- **THEN** the app no longer supplies now playing information

### Requirement: Playback is controlled from the lock screen and headphones
On iOS, play, pause and play/pause-toggle commands from the lock screen, Control Center or a headphone button SHALL act on the current playback exactly as the in-app pause and resume buttons do. Commands that the app does not support SHALL NOT be offered. Commands SHALL have no effect when there is no current playback.

#### Scenario: Pause and resume from the lock screen
- **WHEN** the reader presses pause on the lock screen and then play
- **THEN** the audio pauses and then continues from the paused position, and the in-app playback state follows both changes

#### Scenario: Resume after a long pause
- **WHEN** playback was paused from the lock screen, the app has been left in the background, its process is still alive, and the reader presses play
- **THEN** the audio continues from the paused position

#### Scenario: Skip controls are not offered
- **WHEN** the now playing display is shown
- **THEN** next, previous, seek and skip-interval controls are not enabled

#### Scenario: Command after playback has stopped
- **WHEN** a play command arrives after playback has stopped
- **THEN** no playback is started

### Requirement: Playback state follows pauses made by the system
When the operating system pauses the audio, the playback state SHALL become "paused" with the highlight kept. When the system lets the audio resume and it does so, the state SHALL return to "playing". When it does not resume, the reader SHALL be able to resume from the paused position.

#### Scenario: Phone call that ends
- **WHEN** a phone call interrupts playback and the system signals after the call that audio may resume
- **THEN** the state is "paused" during the call, and "playing" once the audio resumes from the same position

#### Scenario: Headphones are disconnected
- **WHEN** the headphones in use are disconnected during playback
- **THEN** the audio pauses instead of moving to the speaker, the state is "paused", and the resume button continues from the same position

#### Scenario: Reader paused before the interruption
- **WHEN** the reader has paused playback and an interruption then begins and ends
- **THEN** playback stays paused

### Requirement: Synthesis is not started while the iOS app is in the background
On iOS, when playback in the background reaches a segment that has no audio, the system SHALL NOT start synthesis and SHALL change the playback state to "paused", keeping the audio already generated. This SHALL apply to every engine. It SHALL NOT be reported as a failure.

#### Scenario: Ungenerated segment reached in the background
- **WHEN** an episode with segments 0-9 of 20 generated is playing in the background and segment 9 finishes
- **THEN** the state becomes "paused", no model is loaded, and no error is shown

#### Scenario: Reader returns and resumes
- **WHEN** the reader returns to the app after such a pause and presses resume
- **THEN** segment 10 is generated and played, and the episode continues from there

#### Scenario: Resume is pressed while still in the background
- **WHEN** a play command arrives from the lock screen during such a pause
- **THEN** the state remains "paused" and synthesis does not start

#### Scenario: Desktop window is not in front
- **WHEN** playback reaches an ungenerated segment on macOS or Windows while the window is hidden or minimised
- **THEN** the segment is generated and played as before

### Requirement: Synthesis cut off by backgrounding can be continued
On iOS, when the app goes to the background while a segment is being synthesized or its model is being loaded, and that work fails, the system SHALL treat the segment as not yet generated and change the playback state to "paused" rather than reporting a failure. Resuming in the foreground SHALL try the segment again.

#### Scenario: Screen is locked during synthesis
- **WHEN** the reader locks the screen while a segment is being synthesized and the synthesis fails
- **THEN** the state becomes "paused", the audio already generated is kept, and no failure is reported

#### Scenario: Retry in the foreground
- **WHEN** the reader returns and presses resume after such a pause
- **THEN** the same segment is synthesized again and playback continues

#### Scenario: Synthesis finishes in spite of backgrounding
- **WHEN** the synthesis that was running completes successfully after the app went to the background
- **THEN** its audio is stored and played, and the next ungenerated segment pauses playback

#### Scenario: Failure in the foreground
- **WHEN** synthesis fails and the app has been in the foreground throughout that synthesis
- **THEN** the failure is reported to the reader as before
