import SwiftUI
import KeyboardShortcuts

// Allow dragging the window from anywhere
struct DraggableView: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        return DraggingNSView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private class DraggingNSView: NSView {
        var mouseDownLocation: NSPoint?

        override func mouseDown(with event: NSEvent) {
            mouseDownLocation = event.locationInWindow
        }

        override func mouseDragged(with event: NSEvent) {
            guard let mouseDownLocation = mouseDownLocation, let window = window else { return }

            let newOrigin = NSPoint(
                x: window.frame.origin.x + (event.locationInWindow.x - mouseDownLocation.x),
                y: window.frame.origin.y + (event.locationInWindow.y - mouseDownLocation.y)
            )
            window.setFrameOrigin(newOrigin)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var model: String = ""
    @State private var systemPrompt: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false
    @State private var hideInputButtons = false
    @State private var hideTrafficLightButtons = true
    @State private var enableWindowHover = false
    @State private var selectedTab: String = "API"
    @Environment(\.colorScheme) private var colorScheme

    private let placeholderBaseURL = AppConfig.defaultBaseURL
    private let placeholderModel = AppConfig.defaultModel

    var body: some View {
        VStack {
            TabView(selection: $selectedTab) {
                ApiSettingsView(
                    apiKey: $apiKey,
                    baseURL: $baseURL,
                    model: $model,
                    isApiKeyVisible: $isApiKeyVisible,
                    contentPadding: SheetDimensions.contentPadding,
                    placeholderBaseURL: placeholderBaseURL,
                    placeholderModel: placeholderModel
                )
                .tabItem {
                    Label("API", systemImage: "network")
                }
                .tag("API")

                UiSettingsView(
                    hideInputButtons: $hideInputButtons,
                    hideTrafficLightButtons: $hideTrafficLightButtons,
                    enableWindowHover: $enableWindowHover,
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("UI", systemImage: "slider.horizontal.3")
                }
                .tag("UI")

                SystemPromptSettingsView(
                    systemPrompt: $systemPrompt,
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("System", systemImage: "text.bubble")
                }
                .tag("System")

                HotkeysSettingsView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Hotkeys", systemImage: "keyboard")
                }
                .tag("Hotkeys")

                AccessibilitySettingsView(
                    contentPadding: SheetDimensions.contentPadding,
                    isTabSelected: .constant(true)
                )
                .tabItem {
                    Label("Accessibility", systemImage: "hand.raised.fill")
                }
                .tag("Accessibility")
            }

            Spacer()
        }
        .padding()
        .frame(minWidth: 380, idealWidth: 400, maxWidth: 450, minHeight: 450, idealHeight: 500, maxHeight: 500)
        .background(DraggableView().allowsHitTesting(true))
        .background(Color(.windowBackgroundColor))
        .onAppear {
            loadSettings()
        }
        .onDisappear {
            saveSettings()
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
        enableWindowHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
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

        let currentEnableWindowHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
        if currentEnableWindowHover != enableWindowHover {
            UserDefaults.standard.set(enableWindowHover, forKey: AppConfig.enableWindowHoverKey)
            settingsChanged = true
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        // Reload the OpenAI service with the new settings if changed
        if settingsChanged {
            OpenAIService.shared().reload()
        }
    }
}
