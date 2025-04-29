//
//  AtmosApp.swift
//  Atmos
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI
import HotKey
import AppKit
import SwiftOpenAI

// Main app structure
@main
struct AtmosApp: App {
    @StateObject private var appState = AppState()
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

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

            // Add Image menu for screenshot and photo options
            CommandMenu("Image") {
                Button("Select Photo") {
                    NotificationCenter.default.post(name: NSNotification.Name("SelectPhoto"), object: nil)
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Button("Capture Selected Window") {
                    NotificationCenter.default.post(name: NSNotification.Name("CaptureWindow"), object: nil)
                }
                .keyboardShortcut("w", modifiers: [.command, .shift])

                Button("Interactive Screenshot") {
                    NotificationCenter.default.post(name: NSNotification.Name("CaptureInteractive"), object: nil)
                }
                .keyboardShortcut("s", modifiers: [.command, .shift])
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
                await appState.chatAppState.captureSelectedText()
            }
        }
    }

    private func clearChat() {
        DispatchQueue.main.async {
            // Post a notification that will be observed to clear the chat
            NotificationCenter.default.post(name: NSNotification.Name("ClearChat"), object: nil)
        }
    }
}

// App delegate to handle window setup
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Initialize OpenAI service
        _ = OpenAIService.shared()

        // Set the app to not show in dock (optional)
        // NSApp.setActivationPolicy(.accessory)
    }
}
