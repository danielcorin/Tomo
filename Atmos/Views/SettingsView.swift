import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var model: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false
    @Environment(\.colorScheme) private var colorScheme

    private let placeholderBaseURL = APIConfig.defaultBaseURL
    private let placeholderModel = APIConfig.defaultModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("API Settings")
                    .font(.headline)
                    .fontWeight(.bold)

                Spacer()

                Button(action: {
                    appState.showSettings = false
                }) {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
                .modifier(HoverEffectModifier())
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)

            // Divider
            Divider()

            // Form content
            ScrollView {
                VStack(spacing: 16) {
                    // API Key
                    FormField(label: "API Key", systemImage: "key.fill") {
                        HStack(spacing: 4) {
                            if isApiKeyVisible {
                                TextField("sk-...", text: $apiKey)
                                    .textFieldStyle(.plain)
                            } else {
                                SecureField("sk-...", text: $apiKey)
                                    .textFieldStyle(.plain)
                            }

                            Button(action: {
                                isApiKeyVisible.toggle()
                            }) {
                                Image(systemName: isApiKeyVisible ? "eye.slash" : "eye")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .modifier(HoverEffectModifier())
                        }
                        .padding(8)
                        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                        )
                    }

                    // Base URL
                    FormField(label: "Base URL", systemImage: "globe") {
                        TextField(placeholderBaseURL, text: $baseURL)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                    }

                    // Model
                    FormField(label: "Model", systemImage: "cpu") {
                        TextField(placeholderModel, text: $model)
                            .textFieldStyle(.plain)
                            .padding(8)
                            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                            )
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            Divider()

            // Footer with save button
            HStack {
                Spacer()

                Button("Save") {
                    saveSettings()
                }
                .keyboardShortcut(.return, modifiers: [])
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(colorScheme == .dark ? Color.black.opacity(0.2) : Color.white.opacity(0.2))
        .edgesIgnoringSafeArea(.all)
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

        // Load model from UserDefaults
        model = UserDefaults.standard.string(forKey: APIConfig.modelKey) ?? ""
    }

    private func saveSettings() {
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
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

        // Save model if provided
        if !trimmedModel.isEmpty {
            // Check if it actually changed
            let currentModel = UserDefaults.standard.string(forKey: APIConfig.modelKey) ?? ""
            if currentModel != trimmedModel {
                UserDefaults.standard.set(trimmedModel, forKey: APIConfig.modelKey)
                settingsChanged = true
            }
        } else {
            // Remove model from UserDefaults if empty string is provided
            if UserDefaults.standard.string(forKey: APIConfig.modelKey) != nil {
                UserDefaults.standard.removeObject(forKey: APIConfig.modelKey)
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

// Reusable form field component
struct FormField<Content: View>: View {
    let label: String
    let systemImage: String
    let content: Content

    init(label: String, systemImage: String, @ViewBuilder content: () -> Content) {
        self.label = label
        self.systemImage = systemImage
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)

                Text(label)
                    .font(.subheadline)
                    .fontWeight(.medium)
            }

            content
        }
    }
}
