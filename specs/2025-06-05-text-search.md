# Text Search

Add an app-level hotkey for command + F, which when pressed opens a search bar with the input focused.
This should also be a menu item in the app menu.

Pressing escape should close the search bar.

When the user types in the search bar, the app should highlight text matches in the messages.
The selected match should be highlighted in yellow.
The other matches should be highlighted in blue.

There should be
- chevrons to navigate through the matches in both directions
- an "x" to clear the search bar
- a display of the number of matches found and which match is selected (e.g. "n/m")

Pressing enter should cycle through all the matches.

When enter is pressed (or one of the chevrons is pressed) the chat view should autoscroll so that the highlighted match is shown in view.
