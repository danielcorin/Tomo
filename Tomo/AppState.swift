//
//  AppState.swift
//  Tomo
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
    private let logger = Logger(subsystem: "com.wvlen.Tomo", category: "ChatAppState")

    // Reference to the parent AppState for makeVisible access
    weak var parentAppState: AppState?

    init() {
        // Observe the ClearChat notification
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleClearChat),
            name: NSNotification.Name("ClearChat"),
            object: nil
        )
    }

    @objc private func handleClearChat() {
        // Make sure we handle the clear chat properly even if we are currently streaming
        if chatViewModel.isProcessing {
            // The streaming should already be stopped by the StopStreaming notification
            // but we'll make sure here too
            chatViewModel.truncateResponse()
        }

        // Now safe to clear all messages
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
                parentAppState?.makeVisible()

                // Focus the chat input
                NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
            } catch {
                logger.error("Error capturing text: \(error.localizedDescription)")

                // Only show the app for errors that might need user attention
                if let captureError = error as? TextCaptureService.TextCaptureError,
                   captureError == .accessibilityPermissionDenied {
                    parentAppState?.makeVisible()

                    // Focus the chat input
                    NotificationCenter.default.post(name: NSNotification.Name("FocusTextInput"), object: nil)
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
        chatAppState.parentAppState = self
        setupKeyboardShortcuts()

        // Set up window notification observers
        NotificationCenter.default.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(handleWindowSettingsChanged(_:)), name: NSNotification.Name("WindowSettingsChanged"), object: nil)

        // Track when application becomes active/inactive to help sync window visibility state
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidBecomeActive(_:)), name: NSApplication.didBecomeActiveNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(applicationDidResignActive(_:)), name: NSApplication.didResignActiveNotification, object: nil)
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
            KeyboardShortcuts.setShortcut(.init(.w, modifiers: [.control, .option]), for: .captureWindow)
        }

        // Set default interactive screenshot shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureInteractive) == nil {
            // Command+Shift+S
            KeyboardShortcuts.setShortcut(.init(.s, modifiers: [.control, .option]), for: .captureInteractive)
        }

        // Set default full screen capture shortcut if not already set
        if KeyboardShortcuts.getShortcut(for: .captureFullScreen) == nil {
            // Control+Option+F
            KeyboardShortcuts.setShortcut(.init(.f, modifiers: [.control, .option]), for: .captureFullScreen)
        }

        // Register the app toggle action
        KeyboardShortcuts.onKeyUp(for: .toggleApp) { [weak self] in
            self?.toggleVisibility()
        }

        // Register text capture action
        KeyboardShortcuts.onKeyUp(for: .captureSelectedText) { [weak self] in
            // Only post the notification, showing the window is handled after capture
            // similar to the other capture methods
            self?.chatAppState.captureSelectedText()
        }

        // Register window capture action
        KeyboardShortcuts.onKeyUp(for: .captureWindow) {
            // Post the notification for window capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureWindow"), object: nil)
        }

        // Register interactive screenshot action
        KeyboardShortcuts.onKeyUp(for: .captureInteractive) {
            // Post the notification for interactive capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureInteractive"), object: nil)
        }

        // Register full screen capture action
        KeyboardShortcuts.onKeyUp(for: .captureFullScreen) {
            // Post the notification for full screen capture
            NotificationCenter.default.post(name: NSNotification.Name("CaptureFullScreen"), object: nil)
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

            // Apply traffic light settings
            applyTrafficLightButtonSetting(to: window)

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

    @objc private func handleWindowSettingsChanged(_ notification: Notification) {
        if let window = mainWindow ?? NSApp.windows.first {
            applyTrafficLightButtonSetting(to: window)
        }
    }

    private func applyTrafficLightButtonSetting(to window: NSWindow) {
        let hideButtons = UserDefaults.standard.object(forKey: AppConfig.hideTrafficLightButtonsKey) as? Bool ?? true
        window.standardWindowButton(.closeButton)?.isHidden = hideButtons
        window.standardWindowButton(.miniaturizeButton)?.isHidden = hideButtons
        window.standardWindowButton(.zoomButton)?.isHidden = hideButtons
    }

    @objc private func applicationDidBecomeActive(_ notification: Notification) {
        // If the app becomes active, check if our window is visible
        let window = self.mainWindow ?? NSApp.windows.first
        if window?.isVisible ?? false {
            self.isVisible = true
        }
    }

    @objc private func applicationDidResignActive(_ notification: Notification) {
        // We don't automatically set isVisible = false here
        // as the app can resign active but the window might still be visible
        // The visibility toggle logic handles this better
    }

    func toggleVisibility() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            let window = self.mainWindow ?? NSApp.windows.first

            // Check actual window visibility rather than relying solely on isVisible property
            let windowIsActuallyVisible = window?.isVisible ?? false

            // If this is the first toggle and the window is actually visible
            // but we think it's not, or vice versa, sync the state
            if self.isVisible != windowIsActuallyVisible {
                self.isVisible = windowIsActuallyVisible
            }

            // Now toggle the visibility state
            self.isVisible.toggle()

            if self.isVisible {
                // Activate the app and bring it to the foreground
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)

                // Ensure app is frontmost
                if let window = window {
                    window.orderFrontRegardless()
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                }
            } else {
                window?.orderOut(nil)
            }
        }
    }

    func makeVisible() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }

            // Only proceed if the app is not already visible
            if !self.isVisible {
                self.isVisible = true

                let window = self.mainWindow ?? NSApp.windows.first

                // Activate the app and bring it to the foreground
                NSApp.activate(ignoringOtherApps: true)
                window?.makeKeyAndOrderFront(nil)

                // Ensure app is frontmost
                if let window = window {
                    window.orderFrontRegardless()
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                }
            } else {
                // Even if already visible, ensure it's frontmost
                NSApp.activate(ignoringOtherApps: true)
                if let window = self.mainWindow ?? NSApp.windows.first {
                    window.makeKeyAndOrderFront(nil)
                    window.orderFrontRegardless()
                    NSRunningApplication.current.activate(options: [.activateAllWindows])
                }
            }
        }
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}
