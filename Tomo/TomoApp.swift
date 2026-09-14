import AppKit
import HotKey
import Sparkle
import SwiftOpenAI
import SwiftUI

@main
struct TomoApp: App {
    @Environment(\.openWindow) private var openWindow
    @StateObject private var appState = AppState.shared
    @StateObject private var providerManager = ProviderConfigurationManager.shared
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let updaterController: SPUStandardUpdaterController

    init() {
        updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: UpdateChannelSettings.shared, userDriverDelegate: nil)
        appDelegate.appState = AppState.shared
        appDelegate.updaterController = updaterController
        TomoCLICommandService.shared.configure(updater: updaterController.updater)
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environmentObject(providerManager)
                .environmentObject(PersonaManager.shared)
        }
        .handlesExternalEvents(matching: Set(arrayLiteral: "*"))
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.automatic)
        .defaultSize(width: DesignSystem.Size.minWindowWidth, height: DesignSystem.Size.minWindowHeight)
        .commands {
            CommandGroup(replacing: .appInfo) {
                Button("About Tomo") {
                    openWindow(id: "about")
                }

                Divider()

                Button("Install Tomo CLI\u{2026}") {
                    CLIInstaller.installAndPresentResult()
                }
            }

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

                Divider()

                Button("Export Chat\u{2026}") {
                    exportChat()
                }
                .keyboardShortcut("e", modifiers: [.command, .shift])
            }

            CommandGroup(after: .windowSize) {
                EffortSelectorCommand(viewModel: appState.chatAppState.chatViewModel)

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
        .defaultSize(width: 450, height: 500)

        Window("About Tomo", id: "about") {
            AboutSettingsView(
                contentPadding: SheetDimensions.contentPadding
            )
            .padding(SheetDimensions.contentPadding)
            .frame(minWidth: 520, minHeight: 500)
        }
        .windowResizability(.contentMinSize)
        .defaultSize(width: 620, height: 600)
    }

    private func captureSelectedText() {
        appState.chatAppState.captureSelectedText()
    }

    private func clearChat() {
        Task { @MainActor in
            appState.hideSearch()
            await appState.chatAppState.chatViewModel.stopStreamingAndClear()
        }
    }

    private func regenerateLastMessage() {
        let chatViewModel = appState.chatAppState.chatViewModel
        if let lastAssistantMessage = chatViewModel.messages.last(where: { $0.role == .assistant }) {
            chatViewModel.regenerateResponse(forMessageId: lastAssistantMessage.id)
        }
    }

    private func deleteLastMessagePair() {
        appState.chatAppState.chatViewModel.deleteLastMessagePair()
    }

    private func clearPersona() {
        let personaManager = PersonaManager.shared
        if personaManager.selectedPersona != nil {
            personaManager.clearSelection()
        }
    }

    private func exportChat() {
        Task { @MainActor in
            await appState.chatAppState.chatViewModel.exportChat()
        }
    }
}

private struct EffortSelectorCommand: View {
    @ObservedObject var viewModel: ChatViewModel
    @AppStorage("showEffortSelector") private var showEffortSelector = true

    var body: some View {
        Toggle("Show Effort Selector", isOn: $showEffortSelector)
            .keyboardShortcut("e", modifiers: .command)
            .disabled(viewModel.isProcessing)
    }
}
