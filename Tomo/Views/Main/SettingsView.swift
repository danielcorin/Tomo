import SwiftUI
import KeyboardShortcuts
import Sparkle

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
    @State private var systemPrompt: String = ""
    @State private var showAlert = false
    @State private var alertMessage = ""
    @State private var hideInputButtons = false
    @State private var hideTrafficLightButtons = true
    @State private var enableWindowHover = false
    @State private var hideMenuBarIcon = false
    @State private var hideDockIcon = false
    @State private var launchAtLogin = false
    @State private var disableFrostedGlass = false
    @State private var selectedTab: String = "Providers"
    @Environment(\.colorScheme) private var colorScheme

    private let updater: SPUUpdater

    init(updater: SPUUpdater) {
        self.updater = updater
    }

    var body: some View {
        VStack {
            TabView(selection: $selectedTab) {
                ProviderConfigurationView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Providers", systemImage: "server.rack")
                }
                .tag("Providers")

                UiSettingsView(
                    hideInputButtons: $hideInputButtons,
                    hideTrafficLightButtons: $hideTrafficLightButtons,
                    enableWindowHover: $enableWindowHover,
                    hideMenuBarIcon: $hideMenuBarIcon,
                    hideDockIcon: $hideDockIcon,
                    launchAtLogin: $launchAtLogin,
                    disableFrostedGlass: $disableFrostedGlass,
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

                AboutSettingsView(
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("About", systemImage: "info.circle")
                }
                .tag("About")

                UpdaterSettingsView(
                    updater: updater,
                    contentPadding: SheetDimensions.contentPadding
                )
                .tabItem {
                    Label("Updates", systemImage: "arrow.clockwise")
                }
                .tag("Updates")
            }

            Spacer()
        }
        .padding()
        .frame(minWidth: 380, idealWidth: 400, maxWidth: 450, minHeight: 450, idealHeight: 500, maxHeight: 500)
        .background(DraggableView().allowsHitTesting(true))
        .background(Color(.windowBackgroundColor))
        .onAppear {
            loadSettings()
            // Always prioritize the desired tab (handles "Open Provider Settings" case)
            selectedTab = appState.desiredSettingsTab
        }
        .onDisappear {
            saveSettings()
            // Save the selected tab to UserDefaults for persistence
            UserDefaults.standard.set(selectedTab, forKey: AppConfig.lastSelectedSettingsTabKey)
        }
        .onChange(of: selectedTab) { _, newTab in
            // Save immediately when tab changes
            UserDefaults.standard.set(newTab, forKey: AppConfig.lastSelectedSettingsTabKey)
            // Update desired tab to match current selection for next time settings open
            if appState.desiredSettingsTab != newTab {
                appState.desiredSettingsTab = newTab
            }
        }
        .onChange(of: appState.desiredSettingsTab) { _, newTab in
            selectedTab = newTab
        }
        .alert(alertMessage, isPresented: $showAlert) {
            Button("OK", role: .cancel) {}
        }
    }

    private func loadSettings() {
        // Load system prompt from UserDefaults
        systemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey) ?? ""

        // Load UI settings from UserDefaults
        hideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        hideTrafficLightButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
        enableWindowHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
        hideMenuBarIcon = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)
        hideDockIcon = UserDefaults.standard.bool(forKey: AppConfig.hideDockIconKey)
        launchAtLogin = UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        disableFrostedGlass = UserDefaults.standard.bool(forKey: AppConfig.disableFrostedGlassKey)
    }

    private func saveSettings() {
        let trimmedSystemPrompt = systemPrompt.trimmingCharacters(in: .whitespacesAndNewlines)

        // Save system prompt
        // For system prompt, we want to save even if empty (to clear previous prompt)
        let currentSystemPrompt = UserDefaults.standard.string(forKey: AppConfig.systemPromptKey) ?? ""
        if currentSystemPrompt != trimmedSystemPrompt {
            UserDefaults.standard.set(trimmedSystemPrompt, forKey: AppConfig.systemPromptKey)
        }

        // Save UI settings
        let currentHideInputButtons = UserDefaults.standard.bool(forKey: "hideInputButtons")
        if currentHideInputButtons != hideInputButtons {
            UserDefaults.standard.set(hideInputButtons, forKey: "hideInputButtons")

            // Post a notification for the chat input view to update
            NotificationCenter.default.post(name: NSNotification.Name("InputSettingsChanged"), object: nil)
        }

        let currentShowTrafficLightButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
        if currentShowTrafficLightButtons != hideTrafficLightButtons {
            UserDefaults.standard.set(hideTrafficLightButtons, forKey: AppConfig.hideTrafficLightButtonsKey)
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        let currentEnableWindowHover = UserDefaults.standard.bool(forKey: AppConfig.enableWindowHoverKey)
        if currentEnableWindowHover != enableWindowHover {
            UserDefaults.standard.set(enableWindowHover, forKey: AppConfig.enableWindowHoverKey)
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        let currentHideMenuBarIcon = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)
        if currentHideMenuBarIcon != hideMenuBarIcon {
            UserDefaults.standard.set(hideMenuBarIcon, forKey: AppConfig.hideMenuBarIconKey)
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        let currentHideDockIcon = UserDefaults.standard.bool(forKey: AppConfig.hideDockIconKey)
        if currentHideDockIcon != hideDockIcon {
            UserDefaults.standard.set(hideDockIcon, forKey: AppConfig.hideDockIconKey)
            // Post a notification for the window to update
            NotificationCenter.default.post(name: NSNotification.Name("WindowSettingsChanged"), object: nil)
        }

        let currentLaunchAtLogin = UserDefaults.standard.bool(forKey: AppConfig.launchAtLoginKey)
        if currentLaunchAtLogin != launchAtLogin {
            LaunchAtLoginManager.shared.isEnabled = launchAtLogin
        }

        let currentDisableFrostedGlass = UserDefaults.standard.bool(forKey: AppConfig.disableFrostedGlassKey)
        if currentDisableFrostedGlass != disableFrostedGlass {
            UserDefaults.standard.set(disableFrostedGlass, forKey: AppConfig.disableFrostedGlassKey)
            // Post a notification for the UI to update
            NotificationCenter.default.post(name: NSNotification.Name("OpacitySettingsChanged"), object: nil)
        }

        // Provider configuration is now handled by ProviderConfigurationManager
        // OpenAI service reload is handled automatically when providers change
    }
}
