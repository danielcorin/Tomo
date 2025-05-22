# Settings View

Refactor the @SettingsView and included subviews to use the Settings scene from SwiftUI.

Passing a view as the argument to a settings scene in the App declaration causes SwiftUI to enable the app's Settings menu item.
SwiftUI manages displaying and removing the settings view when the user selects the Settings item from the application menu or the equivalent keyboard shortcut.
So we should cleanup the existing manually defined shortcut to show the settings view.
We should also give the settings view an opaque background color.

All existing functionality should be preserved and ported to the new SwiftUI Settings scene.

Let's also refactor @SettingsView to take an approach that uses `Tab`s.
