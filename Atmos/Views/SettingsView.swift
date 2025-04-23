import SwiftUI
import KeyboardShortcuts

// Define preferred sheet dimensions
fileprivate struct SheetDimensions {
    static let width: CGFloat = 500
    static let height: CGFloat = 600
}

// Extend KeyboardShortcuts.Name with our custom shortcut names
extension KeyboardShortcuts.Name {
    static let toggleApp = Self("toggleApp", default: nil)
    static let newConversation = Self("newConversation", default: nil)
    static let submitPrompt = Self("submitPrompt", default: nil)
}

struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    @State private var apiKey: String = ""
    @State private var baseURL: String = ""
    @State private var model: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var isApiKeyVisible = false
    @State private var selectedTab = "API"
    @State private var hideInputButtons = false
    @Environment(\.colorScheme) private var colorScheme

    private let placeholderBaseURL = APIConfig.defaultBaseURL
    private let placeholderModel = APIConfig.defaultModel

    // Constants for consistent spacing
    private let contentPadding: CGFloat = 16
    private let minContentWidth: CGFloat = 240 // Ensures content fits in the 280px min window width
    private let maxContentWidth: CGFloat = 500 // Prevents overly wide content

    var body: some View {
        VStack(spacing: 0) {
            // Header
            HStack {
                Text("Settings")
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
            .padding(.horizontal, contentPadding)
            .padding(.vertical, 12)

            // Divider
            Divider()

            // Tab Selection
            ScrollViewReader { scrollProxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack {
                        Spacer()
                        HStack(spacing: 16) {
                            TabButton(title: "API", systemImage: "network", isSelected: selectedTab == "API") {
                                selectedTab = "API"
                                withAnimation {
                                    scrollProxy.scrollTo("API", anchor: .center)
                                }
                            }
                            .id("API")

                            TabButton(title: "UI", systemImage: "slider.horizontal.3", isSelected: selectedTab == "UI") {
                                selectedTab = "UI"
                                withAnimation {
                                    scrollProxy.scrollTo("UI", anchor: .center)
                                }
                            }
                            .id("UI")

                            TabButton(title: "Hotkeys", systemImage: "keyboard", isSelected: selectedTab == "Hotkeys") {
                                selectedTab = "Hotkeys"
                                withAnimation {
                                    scrollProxy.scrollTo("Hotkeys", anchor: .center)
                                }
                            }
                            .id("Hotkeys")
                        }
                        Spacer()
                    }
                    .padding(.horizontal, contentPadding)
                    .padding(.vertical, 10)
                }
            }

            Divider()

            // Form content
            ScrollView {
                VStack {
                    if selectedTab == "API" {
                        apiSettingsView
                    } else if selectedTab == "UI" {
                        uiSettingsView
                    } else if selectedTab == "Hotkeys" {
                        hotkeysSettingsView
                    }
                }
                .frame(width: SheetDimensions.width - (contentPadding * 2))
                .padding(.vertical, 8)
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
            .padding(.horizontal, contentPadding)
            .padding(.vertical, 12)
        }
        .frame(width: SheetDimensions.width, height: SheetDimensions.height, alignment: .top)
        .onAppear {
            loadSettings()
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private var apiSettingsView: some View {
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

                    if !apiKey.isEmpty {
                        Button(action: {
                            apiKey = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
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
                HStack {
                    TextField(placeholderBaseURL, text: $baseURL)
                        .textFieldStyle(.plain)

                    if !baseURL.isEmpty {
                        Button(action: {
                            baseURL = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
                    }
                }
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }

            // Model
            FormField(label: "Model", systemImage: "cpu") {
                HStack {
                    TextField(placeholderModel, text: $model)
                        .textFieldStyle(.plain)

                    if !model.isEmpty {
                        Button(action: {
                            model = ""
                        }) {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 14))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .modifier(HoverEffectModifier())
                    }
                }
                .padding(8)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
    }

    private var uiSettingsView: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Input area settings
            FormField(label: "Chat Input", systemImage: "bubble.left.and.text.bubble.right") {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Hide input buttons (full-width text editor)", isOn: Binding(
                        get: { hideInputButtons },
                        set: { newValue in
                            hideInputButtons = newValue
                            // Update UserDefaults immediately
                            UserDefaults.standard.set(newValue, forKey: "hideInputButtons")
                            // Post notification for immediate UI update
                            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
                        }
                    ))
                    .padding(.vertical, 8)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hotkeysSettingsView: some View {
        VStack(spacing: 16) {
            FormField(label: "Global Shortcuts", systemImage: "command") {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Configure system-wide keyboard shortcuts to control the app even when it's not in focus")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 4)

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("Toggle App:")
                                .frame(width: 120, alignment: .leading)
                            KeyboardShortcuts.Recorder(for: .toggleApp)
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 8)

                    Text("Changes to keyboard shortcuts are applied immediately")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.top, 4)
                }
                .padding(12)
                .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, contentPadding)
        .frame(maxWidth: .infinity)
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

        // Load UI settings from UserDefaults
        hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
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

        // Save UI settings
        let currentHideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        if currentHideInputButtons != hideInputButtons {
            UserDefaults.standard.set(hideInputButtons, forKey: "hideInputButtons")
            settingsChanged = true

            // Post a notification for the chat input view to update
            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
        }

        // Reload the OpenAI service with the new settings if changed
        if settingsChanged {
            OpenAIService.shared().reload()
        }

        // Close settings after saving
        appState.showSettings = false
    }
}

// Tab button component
struct TabButton: View {
    let title: String
    let systemImage: String
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovering = false
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 16))
                Text(title)
                    .font(.system(size: 15))
                    .fontWeight(.regular)
            }
            .frame(width: 100)
            .padding(.vertical, 10)
            .padding(.horizontal, 16)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(
                        isSelected ? Color.blue.opacity(0.3) :
                            isHovering ? Color.white.opacity(0.2) : Color.clear
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(
                        isSelected ? Color.blue.opacity(0.7) :
                            isHovering ? Color.white.opacity(0.5) : Color.clear,
                        lineWidth: 1.5
                    )
            )
        }
        .buttonStyle(.plain)
        .contentShape(Rectangle()) // Makes entire area clickable
        .onHover { hovering in
            isHovering = hovering
        }
        .foregroundColor(isSelected ? Color.white : Color.white.opacity(0.9))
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
