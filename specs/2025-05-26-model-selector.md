# Model Selector

On the main screen, a model selector should be shown by invoking command + K.
After pressing the hotkey, the selector should appear.
Pressing escape should close the selector.
Pressing the hotkey again should also close the selector.

The selector UI should be render correctly even if the window is its minimum width.

The model selector should contain a list of all of the available models given the configured providers.
Organize the models by provider.

Whatever the user types into that input field should be applied as a fuzzy search criteria against the model names and the providers, filtering down the list based on matches.

The user should be able to press the up and the down arrow to move the selector between the model search results.
If they press enter, the tool should switch to using the highlighted model and it's provider.
