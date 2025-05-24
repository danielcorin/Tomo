# Provider Configuration

We need to modify the @ApiSettingsView to instead be a provider configuration settings view.
We should be able to select from any of the existing pre-configured providers as a type, which will have a hard-coded URL, then it will allow us to enter an API key.
Once we enter this information, we can save the provider and then add to a list of models.

If the provider is a pre-configured provider, we will supply a starting list of models that can be augmented or from which models can be deleted.
After a provider is saved, we should be able to switch between providers and then select a model from the list to be used in the chat.
We will need to save each API key per provider separately in the keychain.

If we add a custom provider where we specify the URL manually, we should also be able to give it a name when we save it so that it can be referenced when switching between configured providers.
With a custom provider, we will need to add at least one model to the list of models before we can save it.

The AddProviderView should be a fill width view that is centered on the screen, shown when the user clicks the "Add Provider" button in the Settings view.


