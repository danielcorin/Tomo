# Test API Button

In @ApiSettingsView.swift add minimal button below the configuration value input fields to make a test api request with the configured provider, model and API key in the @ApiSettingsView.swift
Make the test request by use @OpenAIService.swift to send a "hi" message to the model API.

If the call is successful, show a green UI element.
Otherwise show a red UI element and the full error from the call.
Always allow the user to click the button to retry the connection and update the UI to show the new result.
