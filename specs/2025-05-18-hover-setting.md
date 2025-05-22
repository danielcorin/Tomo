# Hover Setting

Add a setting to @UiSettingsView to toggle the hover effect on the chat view, called "Enable window hover".
This should control `window.level = NSWindow.Level.floating` in @AppState.
The default should be hover off corresponding to `window.level = NSWindow.Level.normal`.

When hover is off, the chat view should be hidden behind other windows if they are brought to the front.
When hover is on, the chat view should be visible above other windows.

The hotkey to toggle the chat visibility should also bring the window to the front.
