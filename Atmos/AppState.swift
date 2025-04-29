//
//  AppState.swift
//  Atmos
//
//  Created by AI on 4/15/25.
//

import Foundation
import SwiftUI
import HotKey
import AppKit
import KeyboardShortcuts
import OSLog

@MainActor
class ChatAppState: ObservableObject {
    @Published var chatViewModel = ChatViewModel()
    private let textCaptureService = TextCaptureService()
    private let logger = Logger(subsystem: "com.wvlen.Atmos", category: "ChatAppState")

    init() {
        // Observe the ClearChat notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleClearChat),
            name: NSNotification.Name("ClearChat"),
            object: nil
        )

        // Register the text capture shortcut
        KeyboardShortcuts.onKeyUp(for: .captureSelectedText) { [weak self] in
            self?.captureSelectedText()
        }
    }

    @objc private func handleClearChat() {
        chatViewModel.clearMessages()
    }

    func captureSelectedText() {
        Task {
            do {
                // Capture the selected text from the current app
                let capturedText = try await textCaptureService.captureSelectedText()

                // Add the text to the chat view model
                await MainActor.run {
                    chatViewModel.addCapturedText(capturedText)
                }

                // Make the app visible to show the captured text
                NSApp.activate(ignoringOtherApps: true)
            } catch {
                logger.error("Error capturing text: \(error.localizedDescription)")

                // Only show the app for errors that might need user attention
                if let captureError = error as? TextCaptureService.TextCaptureError,
                   captureError == .accessibilityPermissionDenied {
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// Main AppState class
@MainActor
class AppState: ObservableObject {
    @Published var showSettings = false
    @Published var isVisible = true
    @Published var chatAppState = ChatAppState()

    private var mainWindow: NSWindow?

    init() {
        setupKeyboardShortcuts()

        // Set up window notification observers
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    private func setupKeyboardShortcuts() {
        // Set default shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .toggleApp) == nil {
            // Control+Option+Space
            KeyboardShortcuts.setShortcut(.init(.space, modifiers: [.control, .option]), for: .toggleApp)
        }

        // Set default text capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureSelectedText) == nil {
            // Control+Option+C
            KeyboardShortcuts.setShortcut(.init(.c, modifiers: [.control, .option]), for: .captureSelectedText)
        }

        // Set default window capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureWindow) == nil {
            // Command+Shift+W
            KeyboardShortcuts.setShortcut(.init(.w, modifiers: [.command, .shift]), for: .captureWindow)
        }

        // Set default interactive screenshot shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureInteractive) == nil {
            // Command+Shift+S
            KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.command, .shift]), for: .captureInteractive)
        }

        // Register the app toggle action
        KeyboardShortcuts.onKeyUp(for: .toggleApp) { [weak self] in
            self?.toggleVisibility()
        }

        // Register window capture action
        KeyboardShortcuts.onKeyUp(for: .captureWindow) {
            NotificationCenter.default.post(name: NSNotification.Name("CaptureWindow"), object: nil)
        }

        // Register interactive screenshot action
        KeyboardShortcuts.onKeyUp(for: .captureInteractive) {
            NotificationCenter.default.post(name: NSNotification.Name("CaptureInteractive"), object: nil)
        }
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

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
