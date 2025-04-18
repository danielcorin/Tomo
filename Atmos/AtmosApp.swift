//
//  AtmosApp.swift
//  Atmos
//
//  Created by Daniel Corin on 4/15/25.
//

import SwiftUI
import HotKey
import AppKit

// AppState class for managing the app's visibility and hotkey
class AppState: ObservableObject {
    @Published var isVisible = true
    @Published var showSettings = false
    private var hotKey: HotKey?
    private var mainWindow: NSWindow?

    init() {
        setupHotKey()

        // Set up window notification observers
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    @objc private func windowDidBecomeMain(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            // Store reference to the main window
            mainWindow = window

            // Configure window appearance
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.backgroundColor = .clear
            window.isOpaque = false
            window.hasShadow = true
            window.level = NSWindow.Level.floating
            window.isMovableByWindowBackground = true
            window.styleMask.insert(.resizable)
            window.standardWindowButton(.closeButton)?.isHidden = true
            window.standardWindowButton(.miniaturizeButton)?.isHidden = true
            window.standardWindowButton(.zoomButton)?.isHidden = true

            // Set min size
            window.minSize = NSSize(width: 280, height: 420)
        }
    }

    @objc private func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow {
            // Hide window instead of closing it
            window.orderOut(nil)
            self.isVisible = false
        }
    }

    private func setupHotKey() {
        hotKey = HotKey(key: .space, modifiers: [.control, .option])
        hotKey?.keyDownHandler = { [weak self] in
            self?.toggleVisibility()
        }
    }

    func toggleVisibility() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            self.isVisible.toggle()

            let window = self.mainWindow ?? NSApp.windows.first

            if self.isVisible {
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)
            } else {
                window?.orderOut(nil)
            }
        }
    }

    func toggleSettings() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.showSettings.toggle()
        }
    }

    func clearChat() {
        DispatchQueue.main.async {
            // Post a notification that will be observed to clear the chat
            NotificationCenter.default.post(name: NSNotification.Name("ClearChat"), object: nil)
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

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
                    appState.clearChat()
                }
                .keyboardShortcut("n", modifiers: .command)
            }

            // Add File menu commands
            CommandGroup(replacing: .appInfo) {
                Button("Settings") {
                    appState.toggleSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }

            // Add command to stop streaming response
            CommandMenu("Edit") {
                Button("Stop Streaming") {
                    NotificationCenter.default.post(name: NSNotification.Name("StopStreaming"), object: nil)
                }
                .keyboardShortcut(".", modifiers: .command)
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
        }
    }
}

// App delegate to handle window setup
class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Set the app to not show in dock (optional)
        // NSApp.setActivationPolicy(.accessory)
    }
}
