//
//  TomoApp.swift
//  Tomo
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI
import HotKey
import AppKit
import SwiftOpenAI

// Main app structure
@main
struct TomoApp: App {
    @StateObject private var appState = AppState.shared // Use the singleton instance
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    init() {
        // Pass the shared appState to the appDelegate
        appDelegate.appState = AppState.shared // Explicitly pass the singleton
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.automatic)
        .commands {
            // Replace default New Window command
            CommandGroup(replacing: .newItem) {
                Button("Show Window") {
                    appState.toggleVisibility()
                }
                .keyboardShortcut("o", modifiers: [.command])

                Button("New Chat") {
                    clearChat()
                }
                .keyboardShortcut("n", modifiers: .command)

                Button("Add File") {
                    NotificationCenter.default.post(name: NSNotification.Name("SelectPhoto"), object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Stop Streaming") {
                    NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)
                }
                .keyboardShortcut(".", modifiers: .command)
            }

            // Add File menu commands
            CommandGroup(replacing: .appInfo) {
                Button("Settings") {
                    toggleSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }


            // Add a keyboard shortcut to focus on the text editor
            CommandGroup(after: .windowSize) {
                Button("Focus Text Input") {
                    NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
                }
                .keyboardShortcut("l", modifiers: .command)
            }
        }
    }

    // Helper functions for commands
    private func toggleSettings() {
        DispatchQueue.main.async {
            appState.showSettings.toggle()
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
            // First stop any streaming response
            NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)

            // Then post a notification that will be observed to clear the chat
            // We use a small delay to ensure stop streaming is processed first
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                NotificationCenter.default.post(name: NSNotification.Name("ClearChat"), object: nil)
            }
        }
    }
}

// App delegate to handle window setup
class AppDelegate: NSObject, NSApplicationDelegate {
    // Add a property to hold the AppState
    weak var appState: AppState?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize OpenAI service
        _ = OpenAIService.shared()

        // Set the app to not show in dock (optional)
        // NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            // Use the stored appState to make the window visible
            appState?.makeVisible()
        }
        return true
    }
}
