import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false

    private let placeholderBaseURL = "https://api.openai.com/v1"
    private let apiKeyIdentifier = "openai.apikey"
    private let baseURLIdentifier = "openai.baseurl"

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
            apiKey = try KeychainService.retrieve(key: apiKeyIdentifier)
        } catch KeychainError.itemNotFound {
            // API key not found, which is fine for first-time setup
        } catch {
            print("Failed to load API key: \(error.localizedDescription)")
        }

        // Load base URL
        do {
            baseURL = try KeychainService.retrieve(key: baseURLIdentifier)
        } catch KeychainError.itemNotFound {
            // Base URL not found, use default
            baseURL = ""
        } catch {
            print("Failed to load base URL: \(error.localizedDescription)")
        }
    }

    private func saveSettings() {
        // Save API key if provided
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedAPIKey.isEmpty {
            do {
                try KeychainService.save(key: apiKeyIdentifier, value: trimmedAPIKey)
            } catch {
                alertMessage = "Failed to save API key: \(error.localizedDescription)"
                showAlert = true
                return
            }
        }

        // Save base URL if provided
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedBaseURL.isEmpty {
            // Validate URL format
            if URL(string: trimmedBaseURL) != nil {
                do {
                    try KeychainService.save(key: baseURLIdentifier, value: trimmedBaseURL)
                } catch {
                    alertMessage = "Failed to save base URL: \(error.localizedDescription)"
                    showAlert = true
                    return
                }
            } else {
                alertMessage = "Invalid URL format"
                showAlert = true
                return
            }
        } else {
            // Delete existing base URL if empty string is provided
            try? KeychainService.delete(key: baseURLIdentifier)
        }

        // Show success and dismiss
        alertMessage = "Settings saved. Please restart the app for changes to take effect."
        showAlert = true

        // Close settings after saving
        appState.showSettings = false
    }
}
