# Persona Selector

We should be able to select a persona from the personas configured in @SystemPromptSettingsView.swift using a selector.
Reusing the model selector, add an option to switch between selecting models and selecting personas.
We can use a segmented control to switch between models and personas.

Similar to Command + K, Command + P should open the selector and show the list of personas.
The same arrow navigation and enter key selection should be supported.

We should also add an additional, distinct information panel to @ChatView.swift to show the persona information.
Similar the the model information panel, if clicked, it should open the persona selector.
