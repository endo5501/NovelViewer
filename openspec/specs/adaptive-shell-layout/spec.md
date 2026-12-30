## Purpose

Shapes the main screen around one question: how much room is left for the body text. The file browser is not part of that question — it lives in a `Drawer` at every display width, as wide as the display allows up to a cap, because a reader goes there to choose what to read next and comes back to the text. What the display width decides is where the search results go: beside the text as a column in the wide layout, over it as an `endDrawer` in the narrow one. That decision is made by a single pure function that never reads `dart:io`'s `Platform`; the width is read in exactly one place, the home screen, and the resolved layout is handed down to the surfaces that change with it. The breakpoint is a Riverpod provider, so a widget test selects either layout by overriding it instead of resizing the viewport.

The file browser drawer opens on launch, once the restoration of the last reading session has settled, so the app begins by asking what to read with the last-read episode already selected. Both drawers open from the app bar or a shortcut, and the file browser drawer also from a double tap in the middle of the vertical viewer, which a reader on a tablet reaches without leaving the text — edge drags stay with the vertical viewer's page turning, and the sides of the page are left free for a later tap-to-turn gesture. The file browser drawer closes on a file selection and stays put across the breakpoint; the end drawer closes when the layout that shows the same panel as a column takes over. Escape dismisses one layer at a time, taking the file browser drawer before the search beneath it and standing aside for a dialog above it. Because a drawer is laid out at the origin at the full height of the shell, where the app bar's own inset handling does not reach, the contents of both drawers are inset by the display's padding so they stay clear of a status bar above and a home indicator below; the inset sits in the drawers rather than in the panels, which are shared with the body.

## Requirements

### Requirement: The shell's shape is decided by display width through a pure function
The system SHALL decide which of two shell layouts to present — narrow or wide — from the display width and a breakpoint, using a single pure function. That function SHALL NOT read `dart:io`'s `Platform`, so the decision is about how much room the body text has rather than about which device is running the application, and so it can be evaluated directly in a unit test for any width.

#### Scenario: A width below the breakpoint selects the narrow layout
- **WHEN** the layout is resolved for a width smaller than the breakpoint
- **THEN** the narrow layout is selected

#### Scenario: A width at or above the breakpoint selects the wide layout
- **WHEN** the layout is resolved for a width equal to or greater than the breakpoint
- **THEN** the wide layout is selected

#### Scenario: The decision is made without touching the platform
- **WHEN** the resolution function is called from a unit test with an explicit width and breakpoint
- **THEN** it returns the corresponding layout regardless of the platform the test itself runs on

### Requirement: The width is read in one place and the breakpoint is injectable
The application SHALL read the display width for the purpose of choosing a shell layout in exactly one place — the home screen — and SHALL distribute the resolved layout to the surfaces that need it rather than letting each of them consult `MediaQuery`. The breakpoint SHALL be exposed as a Riverpod provider so a widget test can select either layout by overriding it, without resizing the test viewport.

The default breakpoint SHALL be 800 logical pixels, the width the desktop build already restores no window smaller than. It is kept at that value now that the left column has moved into a drawer: it remains the narrowest width at which the text viewer and the search results column can share the body without crowding the text. No minimum size is imposed on the native window, so a reader may make one narrower and receive the narrow layout there too.

#### Scenario: Only the home screen resolves the layout
- **WHEN** the widgets that change with the shell layout are inspected
- **THEN** none of them reads `MediaQuery` to decide the layout; each receives the resolved layout from the home screen

#### Scenario: The layout can be selected in tests without resizing the viewport
- **WHEN** a widget test overrides the breakpoint provider with a value greater than the test viewport width
- **THEN** the narrow layout is rendered, and overriding it with a smaller value renders the wide layout

#### Scenario: The default breakpoint matches the desktop's own minimum
- **WHEN** the default breakpoint is compared with the minimum size the desktop build restores a window to
- **THEN** they are the same width, so the fold continues a judgement the desktop build already makes rather than introducing a new one

#### Scenario: A desktop window narrowed past the breakpoint gets the narrow layout
- **WHEN** a desktop window is resized below the breakpoint
- **THEN** the narrow layout is presented there as well, because the search results column would crowd the body text at that width whatever the platform

### Requirement: Drawers do not open from an edge drag
The application SHALL disable the scaffold's edge-drag gestures for both drawers, in both layouts. The vertical text viewer already interprets a horizontal drag as a page turn, so an edge drag that opened a drawer would take page turning away at exactly the edges of the screen.

The pointer-driven ways to open a drawer SHALL be the app bar's buttons, for either drawer, and a double tap in the middle of the vertical viewer, for the file browser drawer alone. No other pointer gesture SHALL open either drawer.

Because the file browser drawer now exists at every display width, the app bar SHALL offer its button at every display width.

#### Scenario: An edge drag does not open a drawer
- **WHEN** the reader drags horizontally from the left or right edge of the screen, in either layout
- **THEN** no drawer opens, and the gesture is left to the viewer beneath

#### Scenario: The app bar opens the drawer
- **WHEN** the reader taps the app bar's drawer button, in either layout
- **THEN** the drawer opens

### Requirement: A double tap in the middle of the vertical viewer opens the file browser drawer
In vertical display mode, two touch taps in quick succession in the middle of the page area SHALL open the file browser drawer, so that a reader on a tablet can go and choose what to read next without reaching for the app bar's corner or a keyboard.

The middle of the page area SHALL be the middle third of its width, over its full height. The left and right thirds SHALL NOT respond to a double tap, so they remain free for a later tap-to-turn gesture.

The trigger SHALL apply only to pointers that have no secondary button — touch and stylus. A mouse already reaches the drawer from the app bar and the keyboard, and a click on the text already means "clear the selection". The distinction SHALL be made from the pointer's device kind rather than from the running platform, so that a tablet with a trackpad keeps the pointer behaviour.

A tap SHALL count towards the double tap only when it opens and clears nothing: it lands where no selection is active and on no marked word. A tap that opens the selection context menu, opens a summary popup, or clears an existing selection SHALL keep that meaning and SHALL NOT start or complete a double tap. The two taps SHALL both land in the middle third, close to each other, and the second SHALL follow the first within the platform's usual double-tap interval. A drag between them — a page swipe or a selection drag — SHALL discard the first tap.

The single tap SHALL keep its existing meanings and respond as quickly as it does today: the viewer SHALL NOT wait to see whether a second tap follows before acting on the first.

Horizontal display mode SHALL NOT respond to this trigger, because there a double tap already selects a word.

A double tap SHALL open the drawer and never close it. While the drawer is open its scrim covers the viewer, so the viewer cannot receive the taps.

#### Scenario: A finger double tap in the middle opens the drawer
- **WHEN** the reader taps twice in quick succession with a finger in the middle third of the page area in vertical mode, with no selection active and not on a marked word
- **THEN** the file browser drawer opens

#### Scenario: A stylus double tap in the middle opens the drawer
- **WHEN** a stylus taps twice in quick succession in the middle third of the page area in vertical mode, with no selection active and not on a marked word
- **THEN** the file browser drawer opens

#### Scenario: A double tap near the side opens nothing
- **WHEN** the reader taps twice in quick succession with a finger in the left third or the right third of the page area in vertical mode
- **THEN** no drawer opens

#### Scenario: A mouse double click opens nothing
- **WHEN** the reader clicks twice in quick succession with a mouse in the middle third of the page area in vertical mode
- **THEN** no drawer opens

#### Scenario: Two taps too far apart in time open nothing
- **WHEN** the reader taps with a finger in the middle third, and taps there again after the double-tap interval has passed
- **THEN** no drawer opens

#### Scenario: Two taps too far apart in space open nothing
- **WHEN** the reader taps twice in quick succession with a finger in the middle third, the second tap well away from the first
- **THEN** no drawer opens

#### Scenario: A swipe between the taps discards the first
- **WHEN** the reader taps with a finger in the middle third, swipes to turn the page, and taps in the middle third again within the double-tap interval of the first tap
- **THEN** no drawer opens

#### Scenario: A tap that clears a selection does not start a double tap
- **WHEN** a selection is active and the reader taps twice in quick succession with a finger in the middle third, outside the selection and not on a marked word
- **THEN** the first tap clears the selection and no drawer opens

#### Scenario: A tap that opens a summary popup does not start a double tap
- **WHEN** the reader taps with a finger on a marked word in the middle third and then taps unmarked text next to it within the double-tap interval
- **THEN** the first tap opens the summary popup and no drawer opens

#### Scenario: A tap inside the selection still opens the menu
- **WHEN** a selection is active and the reader taps with a finger inside it, in the middle third
- **THEN** the selection context menu opens at once, and no drawer opens

#### Scenario: The first tap keeps its immediate meaning
- **WHEN** the reader taps once with a finger on a marked word in vertical mode
- **THEN** the summary popup opens without waiting for the double-tap interval to pass

#### Scenario: Horizontal mode is not affected
- **WHEN** the reader taps twice in quick succession with a finger in the middle of the text in horizontal display mode
- **THEN** no drawer opens, and the double tap keeps its existing meaning in the text

### Requirement: A drawer closes when it stops being useful
The file browser drawer SHALL be closed when the reader selects a file, so that the newly opened text is visible without a further dismissal. It SHALL NOT be closed when the display width crosses the breakpoint, because it is present in both layouts and a reader part-way through choosing would lose their place for no reason.

The end drawer holding the search results SHALL be closed when the layout changes from narrow to wide, so that no drawer is left open over a layout that shows the same panel as a column.

#### Scenario: Selecting a file closes the drawer
- **WHEN** the reader opens the drawer and selects a file from any of its tabs, in either layout
- **THEN** the drawer closes and the selected file is shown in the text viewer

#### Scenario: Widening the window leaves the file browser drawer open
- **WHEN** the file browser drawer is open and the display width grows past the breakpoint
- **THEN** the drawer stays open over the wide layout

#### Scenario: Widening the window closes the drawer
- **WHEN** the end drawer holding the search results is open and the display width grows past the breakpoint
- **THEN** the end drawer is closed and the search results are presented as the right column instead

### Requirement: The left column always lives in a drawer
The application SHALL present the left column — the tabbed file browser — inside a `Drawer` at every display width, in the narrow layout and in the wide layout alike. The left column SHALL NOT occupy a share of the body in either layout; the body is the text viewer, beside the right column when that one is shown.

The drawer SHALL be as wide as the display less 64 logical pixels, capped at 560 logical pixels, so that a long novel title or episode name is readable rather than truncated. The cap keeps the drawer from swallowing a desktop window whole, and subtracting 64 keeps a strip of the body visible on a phone so it stays clear that the drawer is an overlay.

This replaces the earlier rule that the drawer matched the width of a left column in the wide layout: there is no such column any more, and matching it was what kept the panel too narrow to read.

#### Scenario: The wide layout has no left column in its body
- **WHEN** the home screen is rendered in the wide layout
- **THEN** the body contains the text viewer, and the right column when it is visible, and the left column is in neither

#### Scenario: The drawer is reachable in the wide layout
- **WHEN** the drawer is opened in the wide layout
- **THEN** the left column panel is displayed inside it

#### Scenario: The drawer is reachable in the narrow layout
- **WHEN** the drawer is opened in the narrow layout
- **THEN** the left column panel is displayed inside it, at the same width it has in the wide layout for the same display width

#### Scenario: The drawer follows the display width up to the cap
- **WHEN** the drawer is laid out on a display 1440 logical pixels wide
- **THEN** its width is 560 logical pixels

#### Scenario: The drawer leaves a strip of the body visible on a narrow display
- **WHEN** the drawer is laid out on a display 390 logical pixels wide
- **THEN** its width is 326 logical pixels, so the body remains visible beside it

### Requirement: The narrow layout moves the search results into an end drawer
In the narrow layout the application SHALL present the right column — the search results — as an `endDrawer`, and the text viewer SHALL occupy the full width of the body with no column divider. In the wide layout the right column SHALL be laid out beside the text viewer exactly as before, shown or hidden by its own visibility state.

The narrow/wide decision therefore governs the placement of the right column alone. The left column is a drawer either way.

#### Scenario: The narrow layout gives the whole body to the text viewer
- **WHEN** the home screen is rendered in the narrow layout
- **THEN** the body contains the text viewer and no column dividers, and the right column is not inside the body

#### Scenario: The wide layout keeps the right column beside the viewer
- **WHEN** the home screen is rendered in the wide layout with the right column visible
- **THEN** the text viewer and the right column are laid out in a row, separated by a divider, and the scaffold presents no end drawer

### Requirement: The drawers keep their contents clear of the system bars
A drawer is laid out at the origin of the display at the full height of the shell, so it reaches behind whatever the operating system draws over the top and bottom of the screen. The application SHALL inset the contents of both the drawer and the end drawer by the display's own padding, so that the first interactive row of each panel — the left column's tab bar and the search panel's input field — and the last row of each panel's list are reachable rather than sitting under a status bar or a home indicator.

The inset SHALL apply at every display width, because the file browser drawer exists at every display width. On a display that reports no padding it has no visible effect.

The inset SHALL be applied to the contents of the drawers only. The drawer's own surface SHALL continue to fill the height of the display, so the inset shows the drawer's own background rather than whatever lies beneath it.

The panels themselves SHALL NOT carry the inset, so the search panel is unchanged where it sits in the body of the wide layout.

#### Scenario: The left drawer's tabs sit below the status bar
- **WHEN** the drawer is opened on a display that reports a top padding, in either layout
- **THEN** the top of the left column's tab bar is at or below that padding

#### Scenario: The left drawer's contents end above the home indicator
- **WHEN** the drawer is opened on a display that reports a bottom padding, in either layout
- **THEN** the bottom of the left column's contents is at or above the start of that padding

#### Scenario: The search drawer is inset the same way
- **WHEN** the end drawer is opened in the narrow layout on a display that reports top and bottom padding
- **THEN** the search panel's contents are inset by that padding exactly as the left drawer's are

#### Scenario: The drawer's surface still covers the inset area
- **WHEN** a drawer is opened on a display that reports a top padding
- **THEN** the drawer's own surface extends to the top of the display, so no part of the body shows through beside the status bar

#### Scenario: The right column in the body carries no inset
- **WHEN** the home screen is rendered in the wide layout on a display that reports padding
- **THEN** the right column is laid out below the app bar with no inset of its own

### Requirement: The file browser drawer opens once the reading session has been restored
The application SHALL open the file browser drawer on launch, so that the reader begins by choosing what to read rather than in whatever text was last open.

The drawer SHALL NOT be opened until the restoration of the last reading session has settled — whether it restored a novel, found none to restore, or failed. Restoration walks the library directories, so opening the drawer before it settles would show the reader the library root and then replace it with an episode listing under their hands.

Restoration itself is unchanged: it selects the last-read episode, and the file listing opens positioned on the selected file. The reader therefore finds the drawer already resting on where they left off, and dismissing the drawer resumes reading without any further selection.

#### Scenario: A launch with a previous reading session
- **WHEN** the application launches and a previous reading session is restored
- **THEN** the drawer is opened only after the restoration has settled, showing the restored novel's episode listing with the last-read episode selected and scrolled into view

#### Scenario: A first launch with nothing to restore
- **WHEN** the application launches and there is no reading session to restore
- **THEN** the drawer is opened once that is established, showing the library root with nothing selected

#### Scenario: The drawer is not opened while restoration is still running
- **WHEN** the restoration of the last reading session has not yet settled
- **THEN** the drawer is closed, so the replacement of the listing is not shown to the reader

#### Scenario: A failed restoration still opens the drawer
- **WHEN** the restoration of the last reading session fails
- **THEN** the drawer is opened anyway, showing the library root, so a failure never leaves the reader without the file browser

### Requirement: Escape closes an open drawer before anything else
When the file browser drawer is open, the application SHALL treat Escape as a request to close that drawer, and SHALL NOT let the same press end a search session or stop speech. A second press is then handled as it would have been with no drawer open.

This ordering makes Escape act on whatever is in front of the reader. It does not apply while a text input holds focus, where Escape is left to that field as before.

The end drawer holding the search results is not covered by this rule. Dismissing it is itself the end of the search session, so closing it and ending the search are the same act rather than two presses; Escape therefore ends the search session as before, and the end drawer follows.

#### Scenario: Escape closes the drawer and leaves the search running
- **WHEN** the reader presses Escape with the file browser drawer open and a search session active
- **THEN** the drawer closes, and the search session remains active

#### Scenario: A second Escape ends the search
- **WHEN** the reader presses Escape again after the drawer has closed, with the search session still active
- **THEN** the search session ends as it does when no drawer is open

#### Scenario: Escape is unchanged when no drawer is open
- **WHEN** the reader presses Escape with no drawer open
- **THEN** an active search session is ended, and otherwise speech in progress is stopped

#### Scenario: Escape with only the search end drawer open ends the search
- **WHEN** the reader presses Escape in the narrow layout with the search end drawer open and the file browser drawer closed
- **THEN** the search session is ended and the end drawer closes with it, exactly as before this change

### Requirement: The narrow layout fits a portrait phone
The application SHALL lay out without overflow on a portrait phone display of 393 by 852 logical pixels, the size of an iPhone 16, with that display's safe-area insets applied. This SHALL hold for the home screen in the narrow layout, with and without an open file, for both drawers when open, for every dialog the application presents, and for every tab of the settings dialog.

The rule that decides the layout SHALL NOT change for this: the phone is narrower than the breakpoint and so receives the narrow layout, as a portrait iPad mini already does. What the phone adds is a width at which content sized for a tablet or a desktop window no longer fits, so where a surface would exceed the display, it SHALL shrink or scroll to fit rather than overflow. On a wider display each surface SHALL keep the size it has today.

The app bar SHALL keep every action it offers reachable at that width and SHALL leave the title a visible share of the bar, truncated with an ellipsis rather than pushed out. In the narrow layout, creating a new collection and opening the source page of the open episode SHALL be offered in an overflow menu at the end of the bar; every other action SHALL stay a button of its own. In the wide layout both SHALL be buttons of their own and there SHALL be no overflow menu.

#### Scenario: The home screen fits a portrait phone
- **WHEN** the home screen is rendered at 393 by 852 logical pixels with the phone's safe-area insets, with no file open and again with a file open
- **THEN** no layout overflow is reported

#### Scenario: Every dialog fits a portrait phone
- **WHEN** each dialog the application presents is opened at 393 by 852 logical pixels
- **THEN** no layout overflow is reported, and the dialog's actions are reachable

#### Scenario: Every settings tab fits a portrait phone
- **WHEN** the settings dialog is opened at 393 by 852 logical pixels and each of its tabs is selected
- **THEN** no layout overflow is reported

#### Scenario: The app bar keeps its actions and its title
- **WHEN** the home screen is rendered at 393 by 852 logical pixels with a long novel title
- **THEN** every app bar action is present, either as a button or in the overflow menu, and the title is shown truncated rather than hidden

#### Scenario: The overflow menu in the narrow layout
- **WHEN** the user opens the overflow menu in the narrow layout
- **THEN** it offers creating a new collection and opening the source page of the open episode, and each does what its button does in the wide layout

#### Scenario: No overflow menu in the wide layout
- **WHEN** the home screen is rendered in the wide layout
- **THEN** both actions are buttons in the app bar and there is no overflow menu

#### Scenario: A wide display keeps today's sizes
- **WHEN** a dialog is opened on a display wide and tall enough for its current size
- **THEN** it is presented at the size it has today
