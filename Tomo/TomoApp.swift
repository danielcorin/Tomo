//
//  TomoApp.swift
//  Tomo
//
//  Created by Daniel Corin on 4/15/25.
//

import AppKit
import HotKey
import Sparkle
import SwiftOpenAI
import SwiftUI

// This view model class publishes when new updates can be checked by the user
final class CheckForUpdatesViewModel: ObservableObject {
    @Published var canCheckForUpdates = false

    init(updater: SPUUpdater) {
        updater.publisher(for: \.canCheckForUpdates)
            .assign(to: &$canCheckForUpdates)
    }
}

// This is the view for the Check for Updates menu item
struct CheckForUpdatesView: View {
    @ObservedObject private var checkForUpdatesViewModel: CheckForUpdatesViewModel
    private let updater: SPUUpdater

    init(updater: SPUUpdater) {
        self.updater = updater
        checkForUpdatesViewModel = CheckForUpdatesViewModel(updater: updater)
    }

    var body: some View {
        Button("Check for Updates…", action: updater.checkForUpdates)
            .disabled(!checkForUpdatesViewModel.canCheckForUpdates)
    }
}

// Main app structure
@main
struct TomoApp: App {
    @StateObject private var appState = AppState.shared // Use the singleton instance
    @StateObject private var providerManager = ProviderConfigurationManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let updaterController: SPUStandardUpdaterController

    init() {
        // Initialize Sparkle updater
        updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)

        // Optional: Set feed URL programmatically (overrides Info.plist)
        // updaterController.updater.feedURL = URL(string: "https://yourserver.com/appcast.xml")

        // Pass the shared appState to the appDelegate
        appDelegate.appState = AppState.shared // Explicitly pass the singleton
        appDelegate.updaterController = updaterController
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(providerManager)
                .environmentObject(PersonaManager.shared)
                .background(SettingsLinkHandler())
        }
        .handlesExternalEvents(matching: Set(arrayLiteral: "*"))
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.automatic)
        .defaultSize(width: DesignSystem.Size.minWindowWidth, height: DesignSystem.Size.minWindowHeight)
        .commands {
            // Check for Updates command
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }

            // Replace default New Window command
            CommandGroup(replacing: .newItem) {
                // Window & App Operations
                Button("New Chat") {
                    clearChat()
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                // UI Controls
                Button("Show Model Selector") {
                    appState.toggleModelSelector()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Show Persona Selector") {
                    appState.showPersonaSelector()
                }
                .keyboardShortcut("p", modifiers: .command)

                Divider()

                // File Operations
                Button("Add File") {
                    NotificationCenter.default.post(name: NSNotification.Name("SelectPhoto"), object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Divider()

                // Chat Operations
                Button("Stop Streaming") {
                    NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)
                }
                .keyboardShortcut(".", modifiers: .command)

                Button("Regenerate Last Message") {
                    regenerateLastMessage()
                }
                .keyboardShortcut("r", modifiers: .command)

                Button("Delete Last Message Pair") {
                    deleteLastMessagePair()
                }
                .keyboardShortcut("d", modifiers: .command)

                Button("Clear Persona") {
                    clearPersona()
                }
                .keyboardShortcut("e", modifiers: .command)

                Divider()

                Button("Export Chat…") {
                    exportChat()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            // Add a keyboard shortcut to focus on the text editor
            CommandGroup(after: .windowSize) {
                Button("Focus Text Input") {
                    NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
                }
                .keyboardShortcut("l", modifiers: .command)

                Button("Find in Chat") {
                    appState.showSearch()
                }
                .keyboardShortcut("f", modifiers: .command)
            }
        }
        Settings {
            SettingsView(updater: updaterController.updater)
                .environmentObject(appState)
                .environmentObject(providerManager)
        }
    }

    private func captureSelectedText() {
        DispatchQueue.main.async {
            Task {
                appState.chatAppState.captureSelectedText()
            }
        }
    }

    private func clearChat() {
        DispatchQueue.main.async {
            // Close search if it's open
            appState.hideSearch()

            // First stop any streaming response
            NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)

            // Then post a notification that will be observed to clear the chat
            // We use a small delay to ensure stop streaming is processed first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(name: NSNotification.Name("ClearChat"), object: nil)
            }
        }
    }

    private func regenerateLastMessage() {
        DispatchQueue.main.async {
            let chatViewModel = appState.chatAppState.chatViewModel

            // Find the last assistant message
            if let lastAssistantMessage = chatViewModel.messages.last(where: { $0.role == .assistant }) {
                chatViewModel.regenerateResponse(forMessageId: lastAssistantMessage.id)
            }
        }
    }

    private func deleteLastMessagePair() {
        DispatchQueue.main.async {
            let chatViewModel = appState.chatAppState.chatViewModel
            chatViewModel.deleteLastMessagePair()
        }
    }

    private func clearPersona() {
        DispatchQueue.main.async {
            let personaManager = PersonaManager.shared

            // Clear persona if a persona is set
            if personaManager.selectedPersona != nil {
                personaManager.clearSelection()
            }
        }
    }

    private func exportChat() {
        Task { @MainActor in
            await appState.chatAppState.chatViewModel.exportChat()
        }
    }
}

// App delegate to handle window setup
class AppDelegate: NSObject, NSApplicationDelegate {
    // Add a property to hold the AppState
    weak var appState: AppState?
    private var statusBarItem: NSStatusItem?
    weak var updaterController: SPUStandardUpdaterController?

    func applicationDidFinishLaunching(_: Notification) {
        // Disable window tabbing
        NSWindow.allowsAutomaticWindowTabbing = false

        // Initialize OpenAI service
        _ = OpenAIService.shared()

        // Set up menu bar
        setupMenuBar()

        // Set up notification observers for settings changes
        setupNotificationObservers()

        // Apply initial dock icon setting
        applyDockIconSetting()

        // Sync launch at login setting with system
        LaunchAtLoginManager.shared.syncWithSystem()
    }

    private func setupNotificationObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleMenuBarSettingsChanged),
            name: NSNotification.Name("MenuBarSettingsChanged"),
            object: nil
        )

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDockSettingsChanged),
            name: NSNotification.Name("DockSettingsChanged"),
            object: nil
        )
    }

    @objc private func handleMenuBarSettingsChanged() {
        let hideMenuBar = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)

        if hideMenuBar {
            statusBarItem = nil
        } else {
            setupMenuBar()
        }
    }

    @objc private func handleDockSettingsChanged() {
        // Check if settings window is currently open
        let settingsWindow = NSApp.windows.first { window in
            window.title == "Settings" ||
                window.contentViewController?.view.subviews.contains { $0 is NSHostingView<SettingsView> } == true
        }
        let wasSettingsOpen = settingsWindow != nil

        // Check if main window is visible
        let mainWindow = NSApp.windows.first { $0.title == "Tomo" }
        let wasMainWindowVisible = mainWindow?.isVisible == true

        applyDockIconSetting()

        // Restore windows after activation policy change
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if wasSettingsOpen {
                NotificationCenter.default.post(name: NSNotification.Name("OpenSettings"), object: nil)
            }

            if wasMainWindowVisible {
                Task { @MainActor in
                    self.appState?.makeVisible()
                }
            }
        }
    }

    private func applyDockIconSetting() {
        let hideDockIcon = UserDefaults.standard.bool(forKey: AppConfig.hideDockIconKey)

        if hideDockIcon {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
        }
    }

    private func setupMenuBar() {
        let hideMenuBar = UserDefaults.standard.bool(forKey: AppConfig.hideMenuBarIconKey)

        guard !hideMenuBar else { return }

        statusBarItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let statusButton = statusBarItem?.button {
            statusButton.image = NSImage(named: "MenuBarIcon")
            statusButton.image?.isTemplate = true
        }

        let menu = NSMenu()

        menu.addItem(NSMenuItem(title: "Open Tomo", action: #selector(showWindow), keyEquivalent: ""))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Check for Updates...", action: #selector(checkForUpdates), keyEquivalent: ""))
        menu.addItem(NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ","))
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "Quit", action: #selector(quitApp), keyEquivalent: "q"))

        statusBarItem?.menu = menu
    }

    @objc private func showWindow() {
        Task { @MainActor in
            appState?.makeVisible()
        }
    }

    @objc private func checkForUpdates() {
        updaterController?.updater.checkForUpdates()
    }

    @objc private func openPreferences() {
        NotificationCenter.default.post(name: NSNotification.Name("OpenSettings"), object: nil)
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        // Always try to show the main window when app icon is clicked
        Task { @MainActor in
            appState?.makeVisible()
        }
        return true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// Handler for SettingsLink that listens to notifications
struct SettingsLinkHandler: View {
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(NotificationCenter.default.publisher(for: NSNotification.Name("OpenSettings"))) { notification in
                // Extract tab information from notification if provided
                if let userInfo = notification.userInfo,
                   let tab = userInfo["tab"] as? String
                {
                    AppState.shared.openSettingsTab(tab)
                }
                openSettings()
            }
    }
}
