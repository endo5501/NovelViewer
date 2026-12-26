# Spec Delta

## MODIFIED Requirements

### Requirement: Now playing information is shown by the system
On iOS, while an episode is playing or paused, the system's now playing display SHALL show the novel's title and the episode's name, and whether it is playing or paused. While playing, the rate reported to the system SHALL be the read-aloud speed in force. The information SHALL be removed when playback stops or ends, and SHALL NOT be removed while playback moves from one episode to another.

#### Scenario: Lock screen shows the episode
- **WHEN** an episode is playing and the reader looks at the lock screen
- **THEN** the novel's title and the episode's name are shown with a pause control

#### Scenario: Novel title is unknown
- **WHEN** the novel's folder has no stored title
- **THEN** the folder's name is shown in place of the title

#### Scenario: Information is removed on stop
- **WHEN** playback is stopped or reaches the end of the episode
- **THEN** the app no longer supplies now playing information

#### Scenario: Playback moves to another episode
- **WHEN** playback moves from one episode to the next with the screen locked
- **THEN** the episode's name changes to the new one and the display does not disappear in between

#### Scenario: Reported rate follows the speed
- **WHEN** an episode is playing and the reader changes the speed from 1.0 to 1.5 times
- **THEN** the rate reported to the system changes to 1.5

#### Scenario: Reported rate while paused
- **WHEN** playback is paused at a speed of 1.5 times
- **THEN** the rate reported to the system is 0, and it is 1.5 again after resuming
