import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false

    private let placeholderBaseURL = APIConfig.defaultBaseURL

    var body: some View {
        VStack(spacing: 16) {
            Text("API Settings")
                .font(.title)
                .fontWeight(.bold)
                .padding(.top)

            VStack(alignment: .leading, spacing: 8) {
                Text("API Key")
                    .fontWeight(.medium)

                HStack {
                    if isApiKeyVisible {
                        TextField("sk-...", text: $apiKey)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    } else {
                        SecureField("sk-...", text: $apiKey)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }

                    Button(action: {
                        isApiKeyVisible.toggle()
                    }) {
                        Image(systemName: isApiKeyVisible ? "eye.slash" : "eye")
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.bottom, 4)

                Text("Base URL (Optional)")
                    .fontWeight(.medium)
                TextField(placeholderBaseURL, text: $baseURL)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
            }
            .padding(.horizontal)

            Spacer()

            HStack {
                Button("Cancel") {
                    appState.showSettings = false
                }
                .keyboardShortcut(.escape, modifiers: [])

                Spacer()

                Button("Save") {
                    saveSettings()
                }
                .keyboardShortcut(.return, modifiers: [])
                .buttonStyle(.borderedProminent)
            }
            .padding()
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear {
            loadSettings()
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private func loadSettings() {
        // Load API key
        do {
            apiKey = try KeychainService.retrieve(key: APIConfig.apiKeyIdentifier)
        } catch KeychainError.itemNotFound {
            // API key not found, which is fine for first-time setup
        } catch {
            print("Failed to load API key: \(error.localizedDescription)")
        }

        // Load base URL from UserDefaults
        baseURL = UserDefaults.standard.string(forKey: APIConfig.baseURLKey) ?? ""
    }

    private func saveSettings() {
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        var settingsChanged = false

        // Save API key if provided
        if !trimmedAPIKey.isEmpty {
            do {
                try KeychainService.save(key: APIConfig.apiKeyIdentifier, value: trimmedAPIKey)
                settingsChanged = true
            } catch {
                alertMessage = "Failed to save API key: \(error.localizedDescription)"
                showAlert = true
                return
            }
        }

        // Save base URL if provided
        if !trimmedBaseURL.isEmpty {
            // Validate URL format
            if URL(string: trimmedBaseURL) != nil {
                // Check if it actually changed
                let currentBaseURL = UserDefaults.standard.string(forKey: APIConfig.baseURLKey) ?? ""
                if currentBaseURL != trimmedBaseURL {
                    UserDefaults.standard.set(trimmedBaseURL, forKey: APIConfig.baseURLKey)
                    settingsChanged = true
                } else {
                    print("Base URL unchanged: '\(trimmedBaseURL)'")
                }
            } else {
                alertMessage = "Invalid URL format"
                showAlert = true
                return
            }
        } else {
            // Remove base URL from UserDefaults if empty string is provided
            if UserDefaults.standard.string(forKey: APIConfig.baseURLKey) != nil {
                UserDefaults.standard.removeObject(forKey: APIConfig.baseURLKey)
                settingsChanged = true
            }
        }

        // Reload the OpenAI service with the new settings if changed
        if settingsChanged {
            OpenAIService.shared().reload()
        }

        // Show success and dismiss
        alertMessage = "Settings saved successfully."
        showAlert = true

        // Close settings after saving
        appState.showSettings = false
    }
}
