import AppKit
import HotKey
import Sparkle
import SwiftOpenAI
import SwiftUI

@main
struct TomoApp: App {
    @StateObject private var appState = AppState.shared
    @StateObject private var providerManager = ProviderConfigurationManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let updaterController: SPUStandardUpdaterController

    init() {
        updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: nil, userDriverDelegate: nil)
        appDelegate.appState = AppState.shared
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
            CommandGroup(after: .appInfo) {
                CheckForUpdatesView(updater: updaterController.updater)
            }

            CommandGroup(replacing: .newItem) {
                Button("New Chat") {
                    clearChat()
                }
                .keyboardShortcut("n", modifiers: .command)

                Divider()

                Button("Show Model Selector") {
                    appState.toggleModelSelector()
                }
                .keyboardShortcut("k", modifiers: .command)

                Button("Show Persona Selector") {
                    appState.showPersonaSelector()
                }
                .keyboardShortcut("p", modifiers: .command)

                Divider()

                Button("Add File") {
                    NotificationCenter.default.post(name: .selectPhoto, object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Divider()

                Button("Stop Streaming") {
                    NotificationCenter.default.post(name: .stopStreaming, object: nil)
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

                Button("Export Chat\u{2026}") {
                    exportChat()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            CommandGroup(after: .windowSize) {
                Button("Focus Text Input") {
                    NotificationCenter.default.post(name: .focusTextInput, object: nil)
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
            appState.hideSearch()
            NotificationCenter.default.post(name: .stopStreaming, object: nil)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(name: .clearChat, object: nil)
            }
        }
    }

    private func regenerateLastMessage() {
        DispatchQueue.main.async {
            let chatViewModel = appState.chatAppState.chatViewModel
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
