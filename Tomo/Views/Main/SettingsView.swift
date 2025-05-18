import SwiftUI
import KeyboardShortcuts


struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var model: String = ""
    @State private var systemPrompt: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false
    @State private var selectedTab = "API"
    @State private var hideInputButtons = false
    @State private var hideTrafficLightButtons = true
    @Environment(\.colorScheme) private var colorScheme

    private let placeholderBaseURL = AppConfig.defaultBaseURL
    private let placeholderModel = AppConfig.defaultModel

    var body: some View {
        VStack(spacing: 0) {
            // Header
            SheetHeaderView(
                title: "Settings",
                contentPadding: SheetDimensions.contentPadding,
                onClose: { appState.showSettings = false }
            )

            // Divider
            Divider()

            // Tab Selection
            TabSelectionView(
                selectedTab: $selectedTab,
                contentPadding: SheetDimensions.contentPadding,
                tabs: [
                    .init(id: "API", title: "API", systemImage: "network"),
                    .init(id: "Hotkeys", title: "Hotkeys", systemImage: "keyboard"),
                    .init(id: "System", title: "System", systemImage: "text.bubble"),
                    .init(id: "UI", title: "UI", systemImage: "slider.horizontal.3"),
                    .init(id: "Accessibility", title: "Accessibility", systemImage: "hand.raised.fill")
                ]
            )

            Divider()

            // Form content
            ScrollView {
                VStack {
                    if selectedTab == "API" {
                        ApiSettingsView(
                            apiKey: $apiKey,
                            baseURL: $baseURL,
                            model: $model,
                            isApiKeyVisible: $isApiKeyVisible,
                            contentPadding: SheetDimensions.contentPadding,
                            placeholderBaseURL: placeholderBaseURL,
                            placeholderModel: placeholderModel
                        )
                    } else if selectedTab == "System" {
                        SystemPromptSettingsView(
                            systemPrompt: $systemPrompt,
                            contentPadding: SheetDimensions.contentPadding
                        )
                    } else if selectedTab == "UI" {
                        UiSettingsView(
                            hideInputButtons: $hideInputButtons,
                            hideTrafficLightButtons: $hideTrafficLightButtons,
                            contentPadding: SheetDimensions.contentPadding
                        )
                    } else if selectedTab == "Hotkeys" {
                        HotkeysSettingsView(
                            contentPadding: SheetDimensions.contentPadding
                        )
                    } else if selectedTab == "Accessibility" {
                        AccessibilitySettingsView(
                            contentPadding: SheetDimensions.contentPadding,
                            isTabSelected: .init(get: { selectedTab == "Accessibility" }, set: { _ in })
                        )
                    }
                }
                .frame(width: SheetDimensions.width - (SheetDimensions.contentPadding * 2))
                .padding(.vertical, DesignSystem.Spacing.small.rawValue)
            }
            .frame(maxWidth: .infinity)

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
            .padding(.horizontal, SheetDimensions.contentPadding)
            .padding(.vertical, DesignSystem.Spacing.standard.rawValue)
        }
        .frame(width: SheetDimensions.width, height: SheetDimensions.height, alignment: .top)
        .background(DesignSystem.Colors.background.opacity(DesignSystem.Opacity.ultraLight))
        .cornerRadius(DesignSystem.Radius.medium)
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
            apiKey = try KeychainService.retrieve(key: AppConfig.apiKeyIdentifier)
        } catch KeychainError.itemNotFound {
            // API key not found, which is fine for first-time setup
        } catch {
            print("Failed to load API key: \(error.localizedDescription)")
        }

        // Load base URL from UserDefaults
        baseURL = UserDefaults.standard.string(forKey: AppConfig.baseURLKey) ?? ""

        // Load model from UserDefaults
        model = UserDefaults.standard.string(forKey: AppConfig.modelKey) ?? ""

        // Load system prompt from UserDefaults
        systemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey) ?? ""

        // Load UI settings from UserDefaults
        hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        hideTrafficLightButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
    }

    private func saveSettings() {
        let trimmedAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBaseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedModel = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSystemPrompt = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        var settingsChanged = false

        // Save API key if provided
        if !trimmedAPIKey.isEmpty {
            do {
                try KeychainService.save(key: AppConfig.apiKeyIdentifier, value: trimmedAPIKey)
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
                let currentBaseURL = UserDefaults.standard.string(forKey: AppConfig.baseURLKey) ?? ""
                if currentBaseURL != trimmedBaseURL {
                    UserDefaults.standard.set(trimmedBaseURL, forKey: AppConfig.baseURLKey)
                    settingsChanged = true
                }
            } else {
                alertMessage = "Invalid URL format"
                showAlert = true
                return
            }
        } else {
            // Remove base URL from UserDefaults if empty string is provided
            if UserDefaults.standard.string(forKey: AppConfig.baseURLKey) != nil {
                UserDefaults.standard.removeObject(forKey: AppConfig.baseURLKey)
                settingsChanged = true
            }
        }

        // Save model if provided
        if !trimmedModel.isEmpty {
            // Check if it actually changed
            let currentModel = UserDefaults.standard.string(forKey: AppConfig.modelKey) ?? ""
            if currentModel != trimmedModel {
                UserDefaults.standard.set(trimmedModel, forKey: AppConfig.modelKey)
                settingsChanged = true
            }
        } else {
            // Remove model from UserDefaults if empty string is provided
            if UserDefaults.standard.string(forKey: AppConfig.modelKey) != nil {
                UserDefaults.standard.removeObject(forKey: AppConfig.modelKey)
                settingsChanged = true
            }
        }

        // Save system prompt
        // For system prompt, we want to save even if empty (to clear previous prompt)
        let currentSystemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey) ?? ""
        if currentSystemPrompt != trimmedSystemPrompt {
            UserDefaults.standard.set(trimmedSystemPrompt, forKey: AppConfig.systemPromptKey)
            settingsChanged = true
        }

        // Save UI settings
        let currentHideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        if currentHideInputButtons != hideInputButtons {
            UserDefaults.standard.set(hideInputButtons, forKey: "hideInputButtons")
            settingsChanged = true

            // Post a notification for the chat input view to update
            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
        }

        let currentShowTrafficLightButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
        if currentShowTrafficLightButtons != hideTrafficLightButtons {
            UserDefaults.standard.set(hideTrafficLightButtons, forKey: AppConfig.hideTrafficLightButtonsKey)
            settingsChanged = true
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        // Reload the OpenAI service with the new settings if changed
        if settingsChanged {
            OpenAIService.shared().reload()
        }

        // Close settings after saving
        appState.showSettings = false
    }
}
